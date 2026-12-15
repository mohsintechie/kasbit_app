import 'package:flutter/material.dart';
import 'api.dart';
import 'dashboard.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _hide = true, _loading = false;
  String? _error;

  Future<void> _submit() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) {
      setState(() => _error = 'Enter your Student ID and password to continue.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Api.login(_id.text.trim(), _pw.text);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e is String ? e : 'Could not sign in. Check your connection and try again.';
      });
    }
  }

  InputDecoration _dec(String hint, IconData icon, [Widget? suffix]) => InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: muted),
        suffixIcon: suffix,
        filled: true,
        fillColor: bg,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: orange, width: 2)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 72, 24, 84),
              decoration: const BoxDecoration(
                  gradient: heroGradient,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(36))),
              child: const Column(children: [
                LogoBadge(),
                SizedBox(height: 18),
                Text('Khadim Ali Shah Bukhari\nInstitute of Technology',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                SizedBox(height: 6),
                Text('Student portal', style: TextStyle(color: Color(0xFFB8C3D9))),
              ]),
            ),
            Transform.translate(
              offset: const Offset(0, -52),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(color: Color(0x2E0E1C33), blurRadius: 30, offset: Offset(0, 10))]),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(_error!, style: const TextStyle(color: Color(0xFFB3261E)))),
                  const Text('Student ID', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextField(
                      controller: _id,
                      autofillHints: const [AutofillHints.username],
                      decoration: _dec('Enter your Student ID', Icons.person_outline)),
                  const SizedBox(height: 16),
                  const Text('Password', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextField(
                      controller: _pw,
                      obscureText: _hide,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _submit(),
                      decoration: _dec(
                          'Enter your password',
                          Icons.lock_outline,
                          IconButton(
                              tooltip: _hide ? 'Show password' : 'Hide password',
                              icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                              onPressed: () => setState(() => _hide = !_hide)))),
                  const SizedBox(height: 20),
                  Material(
                    color: Colors.transparent,
                    child: Ink(
                      decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(12)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _loading ? null : _submit,
                        child: SizedBox(
                          height: 52,
                          width: double.infinity,
                          child: Center(
                              child: _loading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2.5, color: navy))
                                  : const Text('Sign in',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: navy))),
                        ),
                      ),
                    ),
                  ),
                  Center(child: TextButton(onPressed: () {}, child: const Text('Forgot password?'))),
                ]),
              ),
            ),
          ]),
        ),
      );
}
