/// OTP email delivery configuration.
///
/// To send real OTP emails, set [sendGridApiKey] to your SendGrid API key.
/// Leave it empty to use Supabase Edge Function (if deployed) or dev simulation.
///
/// Get a key: https://sendgrid.com → Settings → API Keys → Create.
/// Do not commit real keys; use .env or --dart-define in production.
const String sendGridApiKey =
    String.fromEnvironment('SENDGRID_API_KEY', defaultValue: '');
const String sendGridFromEmail =
    String.fromEnvironment('SENDGRID_FROM_EMAIL', defaultValue: 'noreply@mti.edu.eg');
const String sendGridFromName =
    String.fromEnvironment('SENDGRID_FROM_NAME', defaultValue: 'MTI ClassTrack');
