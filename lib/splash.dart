import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'dashboard.dart';
import 'login.dart';
import 'onboarding.dart';
import 'theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashState();
}

class _SplashState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    await Future.delayed(const Duration(milliseconds: 2200));
    final seen = (await SharedPreferences.getInstance()).getBool('onboarded') ?? false;
    final session = await Api.hasSession();
    if (!mounted) return;
    final Widget next = session
        ? const DashboardScreen()
        : seen
            ? const LoginScreen()
            : const OnboardingScreen();
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => next));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(gradient: heroGradient),
          child: FadeTransition(
            opacity: _c,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1).animate(
                  CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                LogoBadge(size: 140),
                SizedBox(height: 28),
                Text('KASBIT',
                    style: TextStyle(
                        color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: 3)),
                SizedBox(height: 8),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40),
                  child: Text('Khadim Ali Shah Bukhari Institute of Technology',
                      textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB8C3D9))),
                ),
              ]),
            ),
          ),
        ),
      );
}
