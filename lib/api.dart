import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Student {
  final String id, name, program, semester;
  const Student(this.id, this.name, this.program, this.semester);
}

/// Talks to the KASBIT API. Currently MOCK data: replace the bodies with
/// http calls to [baseUrl] (POST /auth/login, GET /me ...) once the API exists.
class Api {
  static const baseUrl = 'https://api.kasbit.edu.pk'; // TODO
  static const _s = FlutterSecureStorage();

  static Future<bool> hasSession() async => (await _s.read(key: 'token')) != null;

  static Future<Student> login(String id, String password) async {
    await Future.delayed(const Duration(milliseconds: 800)); // simulate network
    if (password.isEmpty) throw 'Incorrect Student ID or password.';
    await _s.write(key: 'token', value: 'demo-token');
    await _s.write(key: 'sid', value: id);
    return Student(id, 'Demo Student', 'BS Computer Science', 'Semester 5');
  }

  static Future<Student> currentStudent() async {
    final id = await _s.read(key: 'sid') ?? '';
    return Student(id, 'Demo Student', 'BS Computer Science', 'Semester 5');
  }

  static Future<void> logout() => _s.deleteAll();
}
