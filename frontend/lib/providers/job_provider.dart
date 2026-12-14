import 'package:flutter/material.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/services/network_client.dart';

class JobProvider extends ChangeNotifier {
  final NetworkClient _networkClient;

  List<Job> _jobs = [];
  List<Job> _employerJobs = [];
  Map<String, int> _candidateCountByJob = {}; // jobId -> candidate count
  int _totalCandidates = 0;
  int _totalInterviews = 0;
  bool _isLoading = false;
  String? _error;

  JobProvider({required NetworkClient networkClient})
      : _networkClient = networkClient;

  List<Job> get jobs => _jobs;
  List<Job> get employerJobs => _employerJobs;
  Map<String, int> get candidateCountByJob => _candidateCountByJob;
  int get totalCandidates => _totalCandidates;
  int get totalInterviews => _totalInterviews;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> fetchActiveJobs({int limit = 100, int offset = 0}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.get(
        '/jobs?limit=$limit&offset=$offset',
      );
      
      final List<dynamic> jobList = response as List<dynamic>;
      _jobs = jobList.map((job) => Job.fromJson(job)).toList();
      
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> fetchEmployerJobs(
    String employerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.get(
        '/jobs/employer/$employerId?limit=$limit&offset=$offset',
      );
      
      final List<dynamic> jobList = response as List<dynamic>;
      _employerJobs = jobList.map((job) => Job.fromJson(job)).toList();
      
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> generateJobDraft({
    required String title,
    String description = '',
    String notes = '',
  }) async {
    try {
      final response = await _networkClient.post('/jobs/generate-draft', {
        'title': title,
        'description': description,
        'notes': notes,
      });
      return response;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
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
      final response = await _networkClient.post('/jobs', {
        'employer_id': employerId,
        'title': title,
        'description': description,
        'rubric': rubric,
      });
      
      return Job.fromJson(response);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<Job> getJob(String jobId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.get('/jobs/$jobId');
      _isLoading = false;
      notifyListeners();
      return Job.fromJson(response);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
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
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final updateData = <String, dynamic>{};
      if (title != null) updateData['title'] = title;
      if (description != null) updateData['description'] = description;
      if (rubric != null) updateData['rubric'] = rubric;
      if (isActive != null) updateData['is_active'] = isActive;

      final response = await _networkClient.patch('/jobs/$jobId', updateData);
      final updatedJob = Job.fromJson(response);

      final empIdx = _employerJobs.indexWhere((j) => j.id == jobId);
      if (empIdx != -1) {
        _employerJobs[empIdx] = updatedJob;
      }
      final jobIdx = _jobs.indexWhere((j) => j.id == jobId);
      if (jobIdx != -1) {
        _jobs[jobIdx] = updatedJob;
      }

      _isLoading = false;
      notifyListeners();
      return updatedJob;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<Job> setJobStatus({
    required String jobId,
    required bool isActive,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.patch(
        '/jobs/$jobId/status?is_active=$isActive',
        {}, // Empty body since is_active is a query parameter
      );
      
      _isLoading = false;
      notifyListeners();
      return Job.fromJson(response);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> loadCandidateCountsForEmployer(
    String employerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // Get all employer jobs
      await fetchEmployerJobs(employerId, limit: limit, offset: offset);
      
      // For each job, get interview count
      _totalInterviews = 0;
      
      for (final job in _employerJobs) {
        try {
          final response = await _networkClient.get(
            '/interviews/job/${job.id}/ranked?limit=100&offset=0',
          );
          
          final List<dynamic> interviews = response as List<dynamic>;
          final count = interviews.length;
          
          _candidateCountByJob[job.id] = count;
          _totalInterviews += count;
        } catch (e) {
          _candidateCountByJob[job.id] = 0;
        }
      }
      
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<int> getTotalCandidatesCount() async {
    try {
      final response = await _networkClient.get(
        '/users/count/role/candidate',
      );
      
      final count = (response as Map<String, dynamic>)['count'] as int;
      _totalCandidates = count;
      notifyListeners();
      return count;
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
}
