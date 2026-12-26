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

  Future<JobApplication> startApplication(String jobId, String uid) async {
    final data = await _client.postAtRoot('/apply/$jobId', {'uid': uid});
    return JobApplication(
      id: data['id'] as String,
      token: data['token'] as String,
      status: data['status'] as String,
    );
  }

  Future<Map<String, dynamic>> interact(
    String jobId,
    String token,
    String action, {
    String? key,
    String? answer,
  }) => _client.postAtRoot('/apply/$jobId', {
    'token': token,
    'action': action,
    if (key != null) 'key': key,
    if (answer != null) 'answer': answer,
  });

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
