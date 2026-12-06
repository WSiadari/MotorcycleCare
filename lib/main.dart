import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config.dart';
import 'data/supabase_backend.dart';
import 'screens/setup_required_screen.dart';
import 'services/local_reminder_notifier.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.useSupabase) {
    // no database connection: say how to build the app with one, nothing else
    runApp(const SetupRequiredApp());
    return;
  }

  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  runApp(MotorcycleCareApp(state: AppState(SupabaseBackend(), notifier: LocalReminderNotifier())));
}
