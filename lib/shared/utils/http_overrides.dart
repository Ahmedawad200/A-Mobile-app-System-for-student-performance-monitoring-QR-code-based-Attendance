import 'dart:io';

/// Secure [HttpOverrides] implementation.
///
/// Intentionally does NOT bypass TLS certificate validation.
class MyHttpOverrides extends HttpOverrides {}
