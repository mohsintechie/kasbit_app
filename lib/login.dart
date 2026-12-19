import 'package:flutter/material.dart';
import 'api.dart';
import 'dashboard.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  final String? notice;
  const LoginScreen({super.key, this.notice});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _hide = true, _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.notice;
  }

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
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
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = 'Could not sign in. Please try again later.'; });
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
                  gradient: heroGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(36))),
              child: const Column(children: [
                LogoBadge(),
                SizedBox(height: 18),
                Text('KASBIT Student Portal',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                SizedBox(height: 6),
                Text('Khadim Ali Shah Bukhari Institute of Technology',
                    textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB8C3D9))),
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
                      textInputAction: TextInputAction.next,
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
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _error = 'Please contact your campus IT office to reset your password.'),
                      child: const Text('Forgot password?', style: TextStyle(color: navy, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      );
}
