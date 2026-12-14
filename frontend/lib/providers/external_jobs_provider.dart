import 'package:flutter/foundation.dart';
import 'package:hirelens/services/network_client.dart';

class ExternalJobsProvider extends ChangeNotifier {
  ExternalJobsProvider({required NetworkClient networkClient})
      : _networkClient = networkClient;

  final NetworkClient _networkClient;
  List<String> _links = const [];
  bool _loading = false;
  String? _error;

  List<String> get links => _links;
  bool get isLoading => _loading;
  String? get error => _error;

  Future<void> fetchLinks() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final response = await _networkClient.get('/background/external-jobs');
      _links = List<String>.unmodifiable(response as List);
    } catch (_) {
      _error = 'Could not load application links.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
