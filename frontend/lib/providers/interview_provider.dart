import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/models/interview.dart';
import 'network_client_provider.dart';

final interviewProvider =
    NotifierProvider<InterviewNotifier, InterviewState>(InterviewNotifier.new);

class InterviewState {
  const InterviewState({
    this.currentInterview,
    this.candidateInterviews = const [],
    this.rankedInterviews = const [],
    this.currentQuestion,
    this.isLoading = false,
    this.error,
  });
  final Interview? currentInterview;
  final List<Interview> candidateInterviews;
  final List<Interview> rankedInterviews;
  final Question? currentQuestion;
  final bool isLoading;
  final String? error;
  bool hasInterviewForJob(String jobId) =>
      candidateInterviews.any((i) => i.jobId == jobId);
  InterviewState copyWith({
    Interview? currentInterview,
    List<Interview>? candidateInterviews,
    List<Interview>? rankedInterviews,
    Question? currentQuestion,
    bool? isLoading,
    String? error,
    bool clearQuestion = false,
  }) =>
      InterviewState(
        currentInterview: currentInterview ?? this.currentInterview,
        candidateInterviews: candidateInterviews ?? this.candidateInterviews,
        rankedInterviews: rankedInterviews ?? this.rankedInterviews,
        currentQuestion:
            clearQuestion ? null : currentQuestion ?? this.currentQuestion,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

class InterviewNotifier extends Notifier<InterviewState> {
  @override
  InterviewState build() => const InterviewState();

  Future<void> startInterview({
    required String candidateId,
    required String jobId,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final response =
          await ref.read(networkClientProvider).post('/interviews', {
        'candidate_id': candidateId,
        'job_id': jobId,
      });

      state = state.copyWith(
          currentInterview: Interview.fromJson(response),
          clearQuestion: true,
          isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> getInterview(String interviewId) async {
    state = state.copyWith(isLoading: true);

    try {
      final response =
          await ref.read(networkClientProvider).get('/interviews/$interviewId');
      state = state.copyWith(
          currentInterview: Interview.fromJson(response), isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> fetchCandidateInterviews(
    String candidateId, {
    int limit = 100,
    int offset = 0,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref.read(networkClientProvider).get(
            '/interviews?candidate_id=$candidateId&limit=$limit&offset=$offset',
          );

      final List<dynamic> interviewList = response as List<dynamic>;
      state = state.copyWith(
          candidateInterviews: interviewList
              .map((i) => Interview.fromJson(i))
              .toList(growable: false),
          isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> getNextQuestion(String interviewId) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref
          .read(networkClientProvider)
          .post('/interviews/$interviewId/next-question', {});

      state = state.copyWith(
          currentQuestion: Question.fromJson(response), isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> submitAnswer(String interviewId, String answer) async {
    state = state.copyWith(isLoading: true);

    try {
      await ref.read(networkClientProvider).post(
        '/interviews/$interviewId/answer',
        {'answer': answer},
      );

      state = state.copyWith(isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> submitInterview(String interviewId) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref
          .read(networkClientProvider)
          .post('/interviews/$interviewId/submit', {});

      state = state.copyWith(
          currentInterview: Interview.fromJson(response), isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<List<InterviewResult>> fetchJobResults(
    String jobId,
    String employerId,
  ) async {
    final response = await ref.read(networkClientProvider).get(
          '/interviews/job/$jobId/results?employer_id=$employerId',
        );
    return (response as List)
        .map((row) => InterviewResult.fromJson(row))
        .toList();
  }

  Future<void> getRankedInterviews(
    String jobId, {
    int limit = 100,
    int offset = 0,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref.read(networkClientProvider).get(
            '/interviews/job/$jobId/ranked?limit=$limit&offset=$offset',
          );

      final List<dynamic> interviewList = response as List<dynamic>;
      state = state.copyWith(
          rankedInterviews: interviewList
              .map((i) => Interview.fromJson(i))
              .toList(growable: false),
          isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<int> getCandidateCountForJob(String jobId) async {
    try {
      final response = await ref.read(networkClientProvider).get(
            '/interviews/job/$jobId/ranked?limit=1&offset=0',
          );

      final List<dynamic> interviewList = response as List<dynamic>;
      return interviewList.length;
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      return 0;
    }
  }

  Future<int> getInterviewCountForEmployer(String employerId) async {
    try {
      // Get all jobs for employer first
      final jobsResponse = await ref.read(networkClientProvider).get(
            '/jobs/employer/$employerId?limit=100&offset=0',
          );

      final List<dynamic> jobsList = jobsResponse as List<dynamic>;

      int totalInterviews = 0;

      // For each job, count ranked interviews
      for (final jobData in jobsList) {
        final jobId = jobData['id'];
        try {
          final interviewsResponse = await ref.read(networkClientProvider).get(
                '/interviews/job/$jobId/ranked?limit=1&offset=0',
              );
          final List<dynamic> interviewsList =
              interviewsResponse as List<dynamic>;
          totalInterviews += interviewsList.length;
        } catch (e) {
          // Skip if error getting interviews for this job
          continue;
        }
      }

      return totalInterviews;
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      return 0;
    }
  }

  void clearError() {
    state = state.copyWith();
  }
}
