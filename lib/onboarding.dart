import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login.dart';
import 'theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _i = 0;
  static const _pages = [
    (Icons.fact_check_outlined, 'Track your attendance', 'See attendance for every course and know where you stand before exams.'),
    (Icons.school_outlined, 'Your transcript, anytime', 'View your results and CGPA semester by semester.'),
    (Icons.menu_book_outlined, 'Your current courses', 'Check the courses you are registered in this semester.'),
  ];

  Future<void> _finish() async {
    (await SharedPreferences.getInstance()).setBool('onboarded', true);
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _finish, child: const Text('Skip'))),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: _pages.length,
              onPageChanged: (v) => setState(() => _i = v),
              itemBuilder: (_, k) {
                final p = _pages[k];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 150,
                      height: 150,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: heroGradient),
                      child: Icon(p.$1, size: 70, color: gold),
                    ),
                    const SizedBox(height: 36),
                    Text(p.$2,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ink)),
                    const SizedBox(height: 12),
                    Text(p.$3,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, height: 1.5, color: muted)),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < _pages.length; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                width: k == _i ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                    color: k == _i ? orange : const Color(0xFFD9DCE3),
                    borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: navy,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: last
                    ? _finish
                    : () => _pc.nextPage(
                        duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: Text(last ? 'Get started' : 'Next'),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
