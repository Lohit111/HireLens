import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/services/network_client.dart';
import 'network_client_provider.dart';
import 'fetch_pages.dart';
import 'package:hirelens/models/interview.dart';

final interviewProvider = Provider<InterviewProvider>(
  (ref) => InterviewProvider(ref.watch(networkClientProvider)),
);

class InterviewProvider {
  const InterviewProvider(this._client);
  final NetworkClient _client;

  Future<Interview> startInterview({
    required String candidateId,
    required String jobId,
  }) async {
    final response = await _client.post('/interviews', {
      'candidate_id': candidateId,
      'job_id': jobId,
    });

    return Interview.fromJson(response);
  }

  Future<Interview> getInterview(String interviewId) async {
    final response = await _client.get('/interviews/$interviewId');
    return Interview.fromJson(response);
  }

  Future<List<Interview>> fetchCandidateInterviews(String candidateId) =>
      fetchPages(
        _client,
        '/interviews?candidate_id=$candidateId',
        Interview.fromJson,
      );

  Future<Question> getNextQuestion(String interviewId) async {
    final response = await _client.post(
      '/interviews/$interviewId/next-question',
      {},
    );

    return Question.fromJson(response);
  }

  Future<bool> submitAnswer(String interviewId, String answer) async {
    final result = await _client.post('/interviews/$interviewId/answer', {
      'answer': answer,
    });
    return result['has_next_question'] as bool;
  }

  Future<Interview> submitInterview(String interviewId) async {
    final response = await _client.post('/interviews/$interviewId/submit', {});

    return Interview.fromJson(response);
  }

  Future<List<InterviewResult>> fetchJobResults(
    String jobId,
    String employerId,
  ) async {
    final response = await _client.get(
      '/interviews/job/$jobId/results?employer_id=$employerId',
    );
    return (response as List)
        .map((row) => InterviewResult.fromJson(row))
        .toList();
  }

  Future<List<Interview>> getRankedInterviews(
    String jobId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final response = await _client.get(
      '/interviews/job/$jobId/ranked?limit=$limit&offset=$offset',
    );

    return (response as List)
        .map((row) => Interview.fromJson(row))
        .toList(growable: false);
  }
}
