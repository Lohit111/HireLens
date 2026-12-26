import 'package:http/http.dart' as http;
import 'dart:convert';

class NetworkClient {
  static const String baseUrl = 'http://localhost:8000/api';
  // static const String baseUrl = 'https://hirelens-api.lohit.online/api';

  final http.Client _client = http.Client();

  // GET request - returns dynamic (map or list)
  Future<dynamic> get(String endpoint) async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception(_parseError(response));
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  // POST request
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) => _post(Uri.parse('$baseUrl$endpoint'), body);

  Future<Map<String, dynamic>> postAtRoot(
    String path,
    Map<String, dynamic> body,
  ) => _post(Uri.parse(baseUrl).replace(path: path), body);

  Future<Map<String, dynamic>> _post(Uri uri, Map<String, dynamic> body) async {
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (response.statusCode != 200) {
      throw ApiException(_parseError(response));
    }
    return jsonDecode(response.body);
  }

  // PATCH request
  Future<Map<String, dynamic>> patch(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _client.patch(
        Uri.parse('$baseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception(_parseError(response));
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  // File upload (multipart)
  Future<Map<String, dynamic>> uploadFile(
    String endpoint,
    String filePath,
    String fileFieldName,
  ) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl$endpoint'),
      );

      // Add file from path
      request.files.add(
        await http.MultipartFile.fromPath(fileFieldName, filePath),
      );

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        return jsonDecode(responseBody);
      } else {
        // Try to parse error details
        try {
          final errorData = jsonDecode(responseBody);
          throw Exception(
            errorData['detail'] ?? 'Upload failed: ${response.statusCode}',
          );
        } catch (e) {
          throw Exception(
            'Upload failed: ${response.statusCode} - $responseBody',
          );
        }
      }
    } catch (e) {
      throw Exception('Upload error: $e');
    }
  }

  String _parseError(http.Response response) {
    try {
      final json = jsonDecode(response.body);
      return json['detail'] ?? 'Unknown error';
    } catch (e) {
      return 'Error ${response.statusCode}: ${response.body}';
    }
  }

  void dispose() {
    _client.close();
  }
}

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
