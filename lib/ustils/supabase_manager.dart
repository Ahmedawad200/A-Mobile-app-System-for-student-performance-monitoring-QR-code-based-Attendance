import 'package:supabase_flutter/supabase_flutter.dart';

import '../Keys constants.dart';

class SupabaseManager {
  static final SupabaseClient client = Supabase.instance.client;

  static Future<void> init() async {
    if (supabaseUrl.isEmpty || supabaseClientKey.isEmpty) {
      throw StateError(
        'Missing SUPABASE_URL and a Supabase key '
        '(SUPABASE_PUBLISHABLE_KEY or SUPABASE_ANON_KEY). '
        'Pass them using --dart-define.',
      );
    }

    final parsedUrl = Uri.tryParse(supabaseUrl);
    final isValidSupabaseUrl = parsedUrl != null &&
        (parsedUrl.scheme == 'https' || parsedUrl.scheme == 'http') &&
        parsedUrl.host.isNotEmpty;
    if (!isValidSupabaseUrl) {
      throw StateError(
        'Invalid SUPABASE_URL. '
        'Expected a full URL like https://your-project.supabase.co',
      );
    }

    // Service role keys must never be embedded in a client app.
    final lowerKey = supabaseClientKey.toLowerCase();
    if (lowerKey.contains('service_role')) {
      throw StateError(
        'Refusing to initialize Supabase with a service role key in client app.',
      );
    }

    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseClientKey,
    );
  }
}
