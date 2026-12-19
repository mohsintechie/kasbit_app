import 'package:flutter/material.dart';
import 'splash.dart';
import 'theme.dart';

void main() => runApp(const KasbitApp());

class KasbitApp extends StatelessWidget {
  const KasbitApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'KASBIT Student Portal',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const SplashScreen(),
      );
}
