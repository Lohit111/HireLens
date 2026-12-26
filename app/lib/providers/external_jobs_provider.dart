import 'package:hirelens/models/external_job.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/services/network_client.dart';
import 'network_client_provider.dart';

final externalJobsProvider = Provider<ExternalJobsProvider>(
  (ref) => ExternalJobsProvider(ref.watch(networkClientProvider)),
);

class ExternalJobsProvider {
  const ExternalJobsProvider(this._client);
  final NetworkClient _client;

  Future<List<ExternalJob>> fetchExternalJobs() async {
    final response = await _client.get(
      '/background/external-jobs?details=true',
    );
    return List<ExternalJob>.unmodifiable(
      (response as List).map(
        (row) => ExternalJob.fromJson(row as Map<String, dynamic>),
      ),
    );
  }
}
