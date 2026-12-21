import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/models/job.dart';
import 'network_client_provider.dart';

final jobProvider = NotifierProvider<JobNotifier, JobState>(JobNotifier.new);

class JobState {
  const JobState({
    this.jobs = const [],
    this.employerJobs = const [],
    this.candidateCountByJob = const {},
    this.totalCandidates = 0,
    this.totalInterviews = 0,
    this.isLoading = false,
    this.error,
  });
  final List<Job> jobs;
  final List<Job> employerJobs;
  final Map<String, int> candidateCountByJob;
  final int totalCandidates;
  final int totalInterviews;
  final bool isLoading;
  final String? error;

  JobState copyWith({
    List<Job>? jobs,
    List<Job>? employerJobs,
    Map<String, int>? candidateCountByJob,
    int? totalCandidates,
    int? totalInterviews,
    bool? isLoading,
    String? error,
  }) =>
      JobState(
        jobs: jobs ?? this.jobs,
        employerJobs: employerJobs ?? this.employerJobs,
        candidateCountByJob: candidateCountByJob ?? this.candidateCountByJob,
        totalCandidates: totalCandidates ?? this.totalCandidates,
        totalInterviews: totalInterviews ?? this.totalInterviews,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

class JobNotifier extends Notifier<JobState> {
  @override
  JobState build() => const JobState();

  Future<void> fetchActiveJobs({int limit = 100, int offset = 0}) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref.read(networkClientProvider).get(
            '/jobs?limit=$limit&offset=$offset',
          );

      final List<dynamic> jobList = response as List<dynamic>;
      state = state.copyWith(
          jobs: jobList.map((job) => Job.fromJson(job)).toList(growable: false),
          isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> fetchEmployerJobs(
    String employerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref.read(networkClientProvider).get(
            '/jobs/employer/$employerId?limit=$limit&offset=$offset',
          );

      final List<dynamic> jobList = response as List<dynamic>;
      state = state.copyWith(
          employerJobs:
              jobList.map((job) => Job.fromJson(job)).toList(growable: false),
          isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<Job> createJob({
    required String employerId,
    required String title,
    required String description,
    required Map<String, dynamic> rubric,
  }) async {
    try {
      final response = await ref.read(networkClientProvider).post('/jobs', {
        'employer_id': employerId,
        'title': title,
        'description': description,
        'rubric': rubric,
      });

      return Job.fromJson(response);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<Job> getJob(String jobId) async {
    state = state.copyWith(isLoading: true);

    try {
      final response =
          await ref.read(networkClientProvider).get('/jobs/$jobId');
      state = state.copyWith(isLoading: false);
      return Job.fromJson(response);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<Job> updateJob({
    required String jobId,
    String? title,
    String? description,
    Map<String, dynamic>? rubric,
    bool? isActive,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final updateData = <String, dynamic>{};
      if (title != null) updateData['title'] = title;
      if (description != null) updateData['description'] = description;
      if (rubric != null) updateData['rubric'] = rubric;
      if (isActive != null) updateData['is_active'] = isActive;

      final response = await ref
          .read(networkClientProvider)
          .patch('/jobs/$jobId', updateData);

      state = state.copyWith(isLoading: false);
      return Job.fromJson(response);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<Job> setJobStatus({
    required String jobId,
    required bool isActive,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref.read(networkClientProvider).patch(
        '/jobs/$jobId/status?is_active=$isActive',
        {}, // Empty body since is_active is a query parameter
      );

      state = state.copyWith(isLoading: false);
      return Job.fromJson(response);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> loadCandidateCountsForEmployer(
    String employerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      // Get all employer jobs
      await fetchEmployerJobs(employerId, limit: limit, offset: offset);

      // For each job, get interview count
      final counts = <String, int>{};
      int total = 0;

      for (final job in state.employerJobs) {
        try {
          final response = await ref.read(networkClientProvider).get(
                '/interviews/job/${job.id}/ranked?limit=100&offset=0',
              );

          final List<dynamic> interviews = response as List<dynamic>;
          final count = interviews.length;

          counts[job.id] = count;
          total += count;
        } catch (e) {
          counts[job.id] = 0;
        }
      }

      state = state.copyWith(
          candidateCountByJob: Map.unmodifiable(counts),
          totalInterviews: total,
          isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<int> getTotalCandidatesCount() async {
    try {
      final response = await ref.read(networkClientProvider).get(
            '/users/count/role/candidate',
          );

      final count = (response as Map<String, dynamic>)['count'] as int;
      state = state.copyWith(totalCandidates: count);
      return count;
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      return 0;
    }
  }

  void clearError() {
    state = state.copyWith();
  }
}
