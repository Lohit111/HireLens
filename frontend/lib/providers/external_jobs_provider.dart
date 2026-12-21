import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/services/network_client.dart';
import 'network_client_provider.dart';

final externalJobsProvider = Provider<ExternalJobsProvider>(
  (ref) => ExternalJobsProvider(ref.watch(networkClientProvider)),
);

class ExternalJobsProvider {
  const ExternalJobsProvider(this._client);
  final NetworkClient _client;

  Future<List<String>> fetchExternalJobs() async {
    final response = await _client.get('/background/external-jobs');
    return List<String>.unmodifiable(response as List);
  }
}
