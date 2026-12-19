import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class KuApi {
  static const _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2/ku-confession/backend/api.php',
  );
  static const _storage = FlutterSecureStorage();

  Uri _uri(String route, [Map<String, String>? query]) {
    final base = Uri.parse(_baseUrl);
    return base.replace(queryParameters: {
      ...base.queryParameters,
      'route': route,
      ...?query,
    });
  }

  Future<String?> get token => _storage.read(key: 'session_token');

  Future<void> _saveToken(String value) =>
      _storage.write(key: 'session_token', value: value);

  Future<void> clearSession() => _storage.delete(key: 'session_token');

  Future<void> checkServer() async {
    await _request('GET', 'config');
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String route, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final session = await token;
    if (session != null) headers['Authorization'] = 'Bearer $session';
    final uri = _uri(route, query);
    try {
      final response = method == 'GET'
          ? await http.get(uri, headers: headers)
          : await http.post(uri, headers: headers, body: jsonEncode(body ?? {}));
      Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw ApiException(
          'The server returned a non-JSON page (HTTP ${response.statusCode}). Check the API_BASE_URL and PHP hosting setup.',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw ApiException('The server returned an unexpected response. Check the API_BASE_URL.');
      }
      final result = decoded;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(result['error'] as String? ?? 'Request failed.');
      }
      return result;
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw const ApiException('Could not connect to the API. Check the API URL and internet connection.');
    } on FormatException {
      throw const ApiException('Invalid API URL. Check the API_BASE_URL build setting.');
    } catch (_) {
      throw const ApiException('Request failed unexpectedly. Please try again.');
    }
  }

  Future<void> register({
    required String nickname,
    required String realName,
    required String phone,
    required String email,
    required String password,
    required bool confirmed18,
  }) async {
    final result = await _request('POST', 'register', body: {
      'nickname': nickname,
      'real_name': realName,
      'phone': phone,
      'email': email,
      'password': password,
      'confirmed_18': confirmed18,
    });
    await _saveToken(result['token'] as String);
  }

  Future<void> login(String email, String password) async {
    final result = await _request('POST', 'login', body: {
      'email': email,
      'password': password,
    });
    await _saveToken(result['token'] as String);
  }

  Future<List<Map<String, dynamic>>> feed({
    required double radius,
    double? latitude,
    double? longitude,
  }) async {
    final query = <String, String>{'radius': radius.round().toString()};
    if (latitude != null && longitude != null) {
      query['lat'] = latitude.toStringAsFixed(2);
      query['lon'] = longitude.toStringAsFixed(2);
    }
    final result = await _request('GET', 'feed', query: query);
    return (result['posts'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<int> createPost({
    required String body,
    required String question,
    required String answer,
  }) async {
    final result = await _request('POST', 'posts', body: {
      'body': body,
      'question': question,
      'answer': answer,
    });
    return result['id'] as int;
  }

  Future<int> verify(int postId, String answer) async {
    final result = await _request('POST', 'verify', body: {
      'post_id': postId,
      'answer': answer,
    });
    return result['conversation_id'] as int;
  }

  Future<void> sendMessage(int conversationId, String body) async {
    await _request('POST', 'messages', body: {
      'conversation_id': conversationId,
      'body': body,
    });
  }

  Future<List<Map<String, dynamic>>> conversations() async {
    final result = await _request('GET', 'conversations');
    return (result['conversations'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<void> reportPost(int postId, String reason) async {
    await _request('POST', 'report', body: {
      'post_id': postId,
      'reason': reason,
    });
  }

  Future<List<Map<String, dynamic>>> pendingMessages() async {
    final result = await _request('GET', 'messages/pending');
    return (result['messages'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<void> acknowledgeMessages(List<int> ids) async {
    if (ids.isEmpty) return;
    await _request('POST', 'messages/ack', body: {'ids': ids});
  }
}