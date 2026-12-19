import 'package:flutter/material.dart';

const navy = Color(0xFF0E1C33);
const navy2 = Color(0xFF17294A);
const gold = Color(0xFFD9A21B);
const orange = Color(0xFFE4771C);
const bg = Color(0xFFF7F5F0);
const ink = Color(0xFF14213A);
const muted = Color(0xFF5F6B7F);
const brandGradient = LinearGradient(colors: [gold, orange]);
const heroGradient = LinearGradient(
    begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [navy2, navy]);

ThemeData buildTheme() => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: navy, primary: navy, secondary: orange),
      scaffoldBackgroundColor: bg,
      // Screens slide in from the right, like a native app.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );

class LogoBadge extends StatelessWidget {
  final double size;
  const LogoBadge({super.key, this.size = 116});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        decoration: BoxDecoration(
            color: Colors.white, shape: BoxShape.circle, border: Border.all(color: gold, width: 4)),
        child: Image.asset('assets/logo.png'),
      );
}
