import 'package:flutter/material.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/services/network_client.dart';

class JobProvider extends ChangeNotifier {
  final NetworkClient _networkClient;

  List<Job> _jobs = [];
  List<Job> _employerJobs = [];
  bool _isLoading = false;
  String? _error;

  JobProvider({required NetworkClient networkClient})
      : _networkClient = networkClient;

  List<Job> get jobs => _jobs;
  List<Job> get employerJobs => _employerJobs;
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

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
