// Use the SDK's bundled Material API for compatibility with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'screens/home_screen.dart';
import 'widgets/workspace.dart';

void main() => runApp(const PrivacyLensApp());

class PrivacyLensApp extends StatelessWidget {
  const PrivacyLensApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: WorkspaceStyle.teal)
        .copyWith(
          primary: WorkspaceStyle.teal,
          onPrimary: Colors.white,
          onSurface: WorkspaceStyle.ink,
          onSurfaceVariant: WorkspaceStyle.muted,
          surface: WorkspaceStyle.paper,
          outline: const Color(0xff688681),
          outlineVariant: WorkspaceStyle.line,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    const buttonShape = StadiumBorder();
    final focusOverlay = WidgetStateProperty.resolveWith<Color?>(
      (states) => states.contains(WidgetState.focused)
          ? WorkspaceStyle.teal.withValues(alpha: .18)
          : null,
    );
    return MaterialApp(
      title: 'PrivacyLens',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        materialTapTargetSize: MaterialTapTargetSize.padded,
        scaffoldBackgroundColor: WorkspaceStyle.paper,
        textTheme: base.textTheme.copyWith(
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 35,
            letterSpacing: -1.1,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          titleSmall: base.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
        ),
        appBarTheme: const AppBarThemeData(
          backgroundColor: Colors.transparent,
          foregroundColor: WorkspaceStyle.ink,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          titleTextStyle: TextStyle(
            color: WorkspaceStyle.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        chipTheme: base.chipTheme.copyWith(shape: buttonShape),
        inputDecorationTheme: InputDecorationThemeData(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: colors.outline),
          ),
          errorMaxLines: 4,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style:
              FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                shape: buttonShape,
              ).copyWith(
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.focused)
                      ? Colors.white.withValues(alpha: .28)
                      : null,
                ),
              ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: Colors.white,
            shape: buttonShape,
          ).copyWith(overlayColor: focusOverlay),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: buttonShape,
          ).copyWith(overlayColor: focusOverlay),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
