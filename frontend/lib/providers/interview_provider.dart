import 'package:flutter/material.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/services/network_client.dart';

class InterviewProvider extends ChangeNotifier {
  final NetworkClient _networkClient;

  Interview? _currentInterview;
  List<Interview> _candidateInterviews = [];
  List<Interview> _rankedInterviews = [];
  Question? _currentQuestion;
  bool _isLoading = false;
  String? _error;

  InterviewProvider({required NetworkClient networkClient})
      : _networkClient = networkClient;

  Interview? get currentInterview => _currentInterview;
  List<Interview> get candidateInterviews => _candidateInterviews;
  List<Interview> get rankedInterviews => _rankedInterviews;
  Question? get currentQuestion => _currentQuestion;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> startInterview({
    required String candidateId,
    required String jobId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.post('/interviews', {
        'candidate_id': candidateId,
        'job_id': jobId,
      });

      _currentInterview = Interview.fromJson(response);
      _currentQuestion = null;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> getInterview(String interviewId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.get('/interviews/$interviewId');
      _currentInterview = Interview.fromJson(response);
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> fetchCandidateInterviews(
    String candidateId, {
    int limit = 100,
    int offset = 0,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.get(
        '/interviews?candidate_id=$candidateId&limit=$limit&offset=$offset',
      );

      final List<dynamic> interviewList = response as List<dynamic>;
      _candidateInterviews =
          interviewList.map((i) => Interview.fromJson(i)).toList();

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> getNextQuestion(String interviewId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response =
          await _networkClient.post('/interviews/$interviewId/next-question', {});

      _currentQuestion = Question.fromJson(response);
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> submitAnswer(String interviewId, String answer) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _networkClient.post(
        '/interviews/$interviewId/answer',
        {'answer': answer},
      );

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> submitInterview(String interviewId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response =
          await _networkClient.post('/interviews/$interviewId/submit', {});

      _currentInterview = Interview.fromJson(response);
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> getRankedInterviews(
    String jobId, {
    int limit = 100,
    int offset = 0,
    String? sortBy,
    String order = 'desc',
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final queryParams = <String, String>{
        'limit': '$limit',
        'offset': '$offset',
        'order': order,
      };
      if (sortBy != null && sortBy.trim().isNotEmpty) {
        queryParams['sort_by'] = sortBy.trim();
      }
      final queryString = Uri(queryParameters: queryParams).query;
      final response = await _networkClient.get(
        '/interviews/job/$jobId/ranked?$queryString',
      );

      final List<dynamic> interviewList = response as List<dynamic>;
      _rankedInterviews =
          interviewList.map((i) => Interview.fromJson(i)).toList();

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<int> getCandidateCountForJob(String jobId) async {
    try {
      final response = await _networkClient.get(
        '/interviews/job/$jobId/ranked?limit=1&offset=0',
      );

      final List<dynamic> interviewList = response as List<dynamic>;
      return interviewList.length;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return 0;
    }
  }

  Future<int> getInterviewCountForEmployer(String employerId) async {
    try {
      // Get all jobs for employer first
      final jobsResponse = await _networkClient.get(
        '/jobs/employer/$employerId?limit=100&offset=0',
      );

      final List<dynamic> jobsList = jobsResponse as List<dynamic>;
      
      int totalInterviews = 0;
      
      // For each job, count ranked interviews
      for (final jobData in jobsList) {
        final jobId = jobData['id'];
        try {
          final interviewsResponse = await _networkClient.get(
            '/interviews/job/$jobId/ranked?limit=1&offset=0',
          );
          final List<dynamic> interviewsList = interviewsResponse as List<dynamic>;
          totalInterviews += interviewsList.length;
        } catch (e) {
          // Skip if error getting interviews for this job
          continue;
        }
      }
      
      return totalInterviews;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return 0;
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Check if candidate has an interview for a specific job
  bool hasInterviewForJob(String jobId) {
    return _candidateInterviews.any((interview) => interview.jobId == jobId);
  }
}
