import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'config.dart';

class Student {
  final String id, name, program, semester;
  const Student(this.id, this.name, this.program, this.semester);

  Map<String, String> toJson() => {'id': id, 'name': name, 'program': program, 'semester': semester};

  factory Student.fromJson(Map<String, dynamic> j) => Student(
        (j['id'] ?? '').toString(),
        (j['name'] ?? '').toString(),
        (j['program'] ?? '').toString(),
        (j['semester'] ?? '').toString(),
      );
}

class PageTile {
  final String key, title;
  const PageTile(this.key, this.title);
}

class ApiException implements Exception {
  final String message;
  final bool unauthorized;
  ApiException(this.message, {this.unauthorized = false});
  @override
  String toString() => message;
}

/// Talks to the KASBIT API and keeps the sign-in token in the phone's secure storage.
class Api {
  static const _s = FlutterSecureStorage();
  static String? _token;
  static Student? student;

  static const _offline = 'Could not reach the server. Check your internet connection.';

  static Map<String, String> get authHeaders => {'Authorization': 'Bearer $_token'};

  /// Photo address. The student ID in the address keeps one student's photo from showing for another.
  static String photoUrl() => '$apiBaseUrl/api/me/photo?v=${student?.id ?? ''}';

  static Future<bool> isOnboarded() async => (await _s.read(key: 'onboarded')) == '1';
  static Future<void> setOnboarded() => _s.write(key: 'onboarded', value: '1');

  /// True when a saved sign-in exists.
  static Future<bool> restore() async {
    _token = await _s.read(key: 'token');
    final j = await _s.read(key: 'student');
    if (_token != null && j != null) {
      student = Student.fromJson(jsonDecode(j) as Map<String, dynamic>);
      return true;
    }
    return false;
  }

  static Future<void> logout() async {
    _token = null;
    student = null;
    await _s.delete(key: 'token');
    await _s.delete(key: 'student');
  }

  static String? _msg(String body) {
    try {
      final m = jsonDecode(body);
      if (m is Map && m['message'] != null) return m['message'].toString();
    } catch (_) {}
    return null;
  }

  static Future<Student> login(String id, String password) async {
    http.Response r;
    try {
      r = await http
          .post(Uri.parse('$apiBaseUrl/api/auth/login'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'studentId': id, 'password': password}))
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException(_offline);
    }
    if (r.statusCode != 200) {
      throw ApiException(_msg(r.body) ?? 'Could not sign in. Please try again later.');
    }
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    final st = Student.fromJson(body['student'] as Map<String, dynamic>);
    _token = body['token'].toString();
    student = st;
    await _s.write(key: 'token', value: _token);
    await _s.write(key: 'student', value: jsonEncode(st.toJson()));
    return st;
  }

  static Future<http.Response> get(String path) async {
    http.Response r;
    try {
      r = await http.get(Uri.parse('$apiBaseUrl$path'), headers: authHeaders).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException(_offline);
    }
    if (r.statusCode == 401) {
      await logout();
      throw ApiException('Your session has expired. Please sign in again.', unauthorized: true);
    }
    if (r.statusCode != 200) {
      throw ApiException(_msg(r.body) ?? 'Something went wrong. Please try again later.');
    }
    return r;
  }

  /// Dashboard tiles the student may see (pages switched off in dbo.AppPages are not sent).
  static Future<List<PageTile>> pages() async {
    final r = await get('/api/pages');
    final list = jsonDecode(r.body) as List<dynamic>;
    return list.map((e) => PageTile(e['key'].toString(), e['title'].toString())).toList();
  }
}
