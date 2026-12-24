import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/services/network_client.dart';
import 'network_client_provider.dart';
import 'fetch_pages.dart';
import 'package:hirelens/models/job.dart';

final jobProvider = Provider<JobProvider>(
  (ref) => JobProvider(ref.watch(networkClientProvider)),
);

class JobProvider {
  const JobProvider(this._client);
  final NetworkClient _client;

  Future<List<Job>> fetchActiveJobs() =>
      fetchPages(_client, '/jobs', Job.fromJson);

  Future<List<Job>> fetchEmployerJobs(String employerId) =>
      fetchPages(_client, '/jobs/employer/$employerId', Job.fromJson);

  Future<Job> createJob({
    required String employerId,
    required String title,
    required String description,
    required Map<String, dynamic> rubric,
  }) async {
    final response = await _client.post('/jobs', {
      'employer_id': employerId,
      'title': title,
      'description': description,
      'rubric': rubric,
    });

    return Job.fromJson(response);
  }

  Future<Job> getJob(String jobId) async {
    final response = await _client.get('/jobs/$jobId');

    return Job.fromJson(response);
  }

  Future<Job> updateJob({
    required String jobId,
    String? title,
    String? description,
    Map<String, dynamic>? rubric,
    bool? isActive,
  }) async {
    final updateData = <String, dynamic>{};
    if (title != null) updateData['title'] = title;
    if (description != null) updateData['description'] = description;
    if (rubric != null) updateData['rubric'] = rubric;
    if (isActive != null) updateData['is_active'] = isActive;

    final response = await _client.patch('/jobs/$jobId', updateData);

    return Job.fromJson(response);
  }

  Future<Job> setJobStatus({
    required String jobId,
    required bool isActive,
  }) async {
    final response = await _client.patch(
      '/jobs/$jobId/status?is_active=$isActive',
      {}, // Empty body since is_active is a query parameter
    );

    return Job.fromJson(response);
  }

  Future<int> getTotalCandidatesCount() async {
    final response = await _client.get('/users/count/role/candidate');

    final count = (response as Map<String, dynamic>)['count'] as int;
    return count;
  }
}
