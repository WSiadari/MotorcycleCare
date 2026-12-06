import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';

/// The app built without the Supabase settings: it only shows [SetupRequiredScreen].
class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MotorcycleCare',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const SetupRequiredScreen(),
      );
}

/// Says that this build has no database connection and how to build it with one. No buttons, no way into the app.
class SetupRequiredScreen extends StatelessWidget {
  const SetupRequiredScreen({super.key});

  static const title = 'MotorcycleCare is not set up';
  static const body = 'This build has no database connection. Build it again with the Supabase settings:';
  static const command = 'flutter run --dart-define-from-file=supabase.json';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const ExcludeSemantics(child: AppIcon('alert', color: AppColors.accentStrong, size: 48)),
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: Text(title, textAlign: TextAlign.center, style: ts(20, bold, AppColors.text, 1.3)),
                ),
                const SizedBox(height: 12),
                Text(body, textAlign: TextAlign.center, style: ts(15, regular, AppColors.muted, 1.45)),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    command,
                    textAlign: TextAlign.center,
                    style: ts(13, medium, AppColors.text, 1.4)
                        .copyWith(fontFamily: 'monospace', fontFamilyFallback: const ['Courier New', 'Courier']),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
