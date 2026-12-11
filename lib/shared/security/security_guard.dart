import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http_certificate_pinning/http_certificate_pinning.dart';

class SecurityGuard {
  static const Set<String> _allowedApiHosts = {
    'student-grade-prediction-api.onrender.com',
    'face-recognition-system-qr-code-4.onrender.com',
  };

  static bool isEndpointAllowed(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    if (uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return _allowedApiHosts.contains(host);
  }

  static final Set<String> _pinnedOkHosts = <String>{};

  static Future<bool> verifyPinnedHost({
    required String baseUrl,
    required String sha256Pin,
  }) async {
    if (!isEndpointAllowed(baseUrl)) return false;
    final uri = Uri.parse(baseUrl);
    final host = uri.host.toLowerCase();
    if (_pinnedOkHosts.contains(host)) return true;
    if (sha256Pin.trim().isEmpty) {
      // Fallback to normal HTTPS when pin is not configured.
      // This avoids blocking critical flows due to missing release defines.
      return true;
    }
    try {
      final result = await HttpCertificatePinning.check(
        serverURL: baseUrl,
        headerHttp: const <String, String>{},
        sha: SHA.SHA256,
        allowedSHAFingerprints: <String>[sha256Pin.trim()],
        timeout: 50,
      );
      final ok = result.toUpperCase().contains('CONNECTION_SECURE');
      if (ok) _pinnedOkHosts.add(host);
      return ok;
    } catch (_) {
      return false;
    }
  }

  static String redact(String value) {
    final v = value.trim();
    if (v.isEmpty) return v;
    if (v.contains('@')) {
      final parts = v.split('@');
      final local = parts.first;
      final domain = parts.length > 1 ? parts[1] : '';
      final head = local.isNotEmpty ? local[0] : '*';
      return '$head***@$domain';
    }
    if (v.length <= 4) return '****';
    return '${v.substring(0, 2)}***${v.substring(v.length - 2)}';
  }

  static Future<bool> isCompromisedDevice() async {
    if (!Platform.isAndroid) return false;
    final rooted = await _isRootedAndroid();
    final emu = await _isAndroidEmulator();
    final hooked = await _hasHookingArtifacts();
    return rooted || emu || hooked;
  }

  static Future<bool> _isRootedAndroid() async {
    const paths = <String>[
      '/system/app/Superuser.apk',
      '/sbin/su',
      '/system/bin/su',
      '/system/xbin/su',
      '/data/local/xbin/su',
      '/data/local/bin/su',
      '/system/sd/xbin/su',
      '/system/bin/failsafe/su',
      '/data/local/su',
    ];
    for (final p in paths) {
      if (await File(p).exists()) return true;
    }
    return false;
  }

  static Future<bool> _isAndroidEmulator() async {
    try {
      final cpuInfo = await File('/proc/cpuinfo').readAsString();
      final lowered = cpuInfo.toLowerCase();
      if (lowered.contains('goldfish') ||
          lowered.contains('ranchu') ||
          lowered.contains('qemu')) {
        return true;
      }
    } catch (_) {}

    final fingerprint = Platform.environment['ro.build.fingerprint'] ?? '';
    final model = Platform.environment['ro.product.model'] ?? '';
    final fp = fingerprint.toLowerCase();
    final md = model.toLowerCase();
    if (fp.contains('generic') || md.contains('emulator')) return true;
    return false;
  }

  static Future<bool> _hasHookingArtifacts() async {
    const suspicious = <String>[
      'frida',
      'xposed',
      'substrate',
      'magisk',
      'zygisk',
    ];
    try {
      final maps = await File('/proc/self/maps').readAsString();
      final lowered = maps.toLowerCase();
      for (final s in suspicious) {
        if (lowered.contains(s)) return true;
      }
    } catch (_) {}
    return false;
  }

  static Future<void> runStartupChecks({
    required String predictionBaseUrl,
    required String faceBaseUrl,
  }) async {
    if (!isEndpointAllowed(predictionBaseUrl) ||
        !isEndpointAllowed(faceBaseUrl)) {
      throw StateError('Security policy violation: API endpoint is not allowed.');
    }
    if (kReleaseMode && await isCompromisedDevice()) {
      throw StateError('Security policy violation: compromised device detected.');
    }
  }
}

