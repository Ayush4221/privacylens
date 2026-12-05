import 'package:flutter/material.dart';

import 'screens/home_screen.dart';

void main() => runApp(const PrivacyLensApp());

class PrivacyLensApp extends StatelessWidget {
  const PrivacyLensApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: const Color(0xff096357));
    return MaterialApp(
      title: 'PrivacyLens',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colors,
        scaffoldBackgroundColor: const Color(0xfff3f7f5),
        appBarTheme: const AppBarThemeData(
          backgroundColor: Color(0xfff3f7f5),
          foregroundColor: Color(0xff183531),
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: const InputDecorationThemeData(
          border: OutlineInputBorder(),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
