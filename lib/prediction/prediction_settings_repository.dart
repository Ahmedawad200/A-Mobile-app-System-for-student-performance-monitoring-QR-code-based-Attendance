import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../Keys constants.dart';
import '../services/secure_storage_service.dart';
import '../shared/security/security_guard.dart';
import 'prediction.dart';
import 'prediction_api_config_repository.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// Standard weights — source of truth.
// Midterm 40% | Assignments+Quizzes 20% | Lecture att 30% | Section att 10%
// ═══════════════════════════════════════════════════════════════════════════════

PredictionModeConfig get defaultWeightsWithLab => const PredictionModeConfig(
  mode: PredictionMode.mode3Custom,
  attendanceWeight: 30,
  sectionAttendanceWeight: 0,
  assignmentsWeight: 10,
  quizzesWeight: 10,
  practicalWeight: 10,
  midtermWeight: 40,
  finalMax: 50,
);

PredictionModeConfig get defaultWeightsNoLab => const PredictionModeConfig(
  mode: PredictionMode.mode3Custom,
  attendanceWeight: 30,
  sectionAttendanceWeight: 10,
  assignmentsWeight: 10,
  quizzesWeight: 10,
  practicalWeight: 0,
  midtermWeight: 40,
  finalMax: 60,
);

class PredictionSettingsRepository {
  static const _baseKey      = 'prediction_settings_v1';
  static const _templatesKey = 'prediction_templates_v1';

  /// true  → templates stored in backend RAM only; Realtime broadcast on save.
  /// false → persist to SecureStorage + Supabase table.
  static const bool ephemeralTemplates = true;

  static const String broadcastEventTemplateUpdated = 'mode3_template_updated';

  /// In-memory session cache.
  static final Map<String, PredictionModeConfig> _sessionTemplates = {};
  // Avoid duplicated concurrent backend fetches for same faculty/template key.
  static final Map<String, Future<PredictionModeConfig?>>
      _inFlightTemplateFetch = {};
  // Cooldown after null/timeout result to avoid hammering backend repeatedly.
  static final Map<String, DateTime> _templateNullCooldownUntil = {};
  static const Duration _nullTemplateCooldown = Duration(seconds: 45);

  static String _sessionKey(String facultyId, bool hasLab) =>
      '$facultyId|$hasLab';

  static void applyTemplateFromBroadcast({
    required String facultyId,
    required bool hasLab,
    required PredictionModeConfig config,
  }) {
    final key = _sessionKey(facultyId, hasLab);
    if (kDebugMode) {
      debugPrint('💾 [PredictionSettingsRepository] Session cache SET: key="$key", config=$config');
    }
    _sessionTemplates[key] = config;
  }

  static PredictionModeConfig? getSessionTemplate({
    required String facultyId,
    required bool hasLab,
  }) {
    final key = _sessionKey(facultyId, hasLab);
    final cached = _sessionTemplates[key];
    if (kDebugMode) {
      if (cached != null) {
        debugPrint('💾 [PredictionSettingsRepository] Session cache HIT: key="$key"');
      } else {
        debugPrint('💾 [PredictionSettingsRepository] Session cache MISS: key="$key"');
      }
    }
    return cached;
  }

  static void clearSessionTemplateForFaculty(String facultyId) {
    final keyWithLab  = _sessionKey(facultyId, true);
    final keyNoLab    = _sessionKey(facultyId, false);
    _sessionTemplates.remove(keyWithLab);
    _sessionTemplates.remove(keyNoLab);
    if (kDebugMode) {
      debugPrint('🗑️  [PredictionSettingsRepository] Session cache CLEARED for facultyId="$facultyId"');
    }
  }

  static final Map<String, RealtimeChannel> _broadcastChannels = {};

  static const String remoteTemplatesTable = 'prediction_mode3_templates';

  final SupabaseClient _supabase;
  final PredictionApiConfigRepository _apiConfigRepository;

  PredictionSettingsRepository({
    SupabaseClient? supabase,
    PredictionApiConfigRepository? apiConfigRepository,
  })  : _supabase = supabase ?? Supabase.instance.client,
        _apiConfigRepository =
            apiConfigRepository ?? PredictionApiConfigRepository();

  static const String _backendTemplatePath = '/mode3-template';
  static const Duration _backendRequestTimeout = Duration(seconds: 12);

  String _sanitizeBaseUrl(String value) {
    var normalized = value.trim().replaceAll('"', '').replaceAll("'", '');
    if (normalized.startsWith('httpss://')) {
      normalized = normalized.replaceFirst('httpss://', 'https://');
    }
    return normalized;
  }

  Future<String> _resolvePredictionBaseUrl() async {
    final saved = await _apiConfigRepository.getBaseUrl();
    final resolved = _sanitizeBaseUrl(saved ?? predictionApiBaseUrl);
    if (!SecurityGuard.isEndpointAllowed(resolved)) {
      throw StateError('Blocked prediction endpoint by security policy.');
    }
    if (kDebugMode) {
      debugPrint('🌐 [_resolvePredictionBaseUrl] saved="$saved" → using="$resolved"');
    }
    return resolved;
  }

  Future<void> _enforcePinnedPredictionEndpoint(String baseUrl) async {
    final ok = await SecurityGuard.verifyPinnedHost(
      baseUrl: baseUrl,
      sha256Pin: predictionApiSha256Pin,
    );
    if (!ok) {
      throw StateError('Prediction endpoint pinning verification failed.');
    }
  }

  // ─── Backend template GET ──────────────────────────────────────────────────

  Future<PredictionModeConfig?> _getBackendTemplate({
    required String facultyId,
    required bool hasLab,
  }) async {
    if (kDebugMode) {
      debugPrint('\n── [_getBackendTemplate] facultyId="$facultyId", hasLab=$hasLab ──');
    }
    try {
      final base = await _resolvePredictionBaseUrl();
      await _enforcePinnedPredictionEndpoint(base);
      final uri = Uri.parse(
        '$base$_backendTemplatePath?faculty_id=$facultyId&has_lab=${hasLab ? "true" : "false"}',
      );
      if (kDebugMode) {
        debugPrint('📤 [_getBackendTemplate] GET $uri');
      }

      final resp = await http.get(
        uri,
        headers: const {
          'Content-Type': 'application/json',
          'ngrok-skip-browser-warning': 'true',
        },
      ).timeout(_backendRequestTimeout);

      if (kDebugMode) {
        debugPrint('📥 [_getBackendTemplate] status: ${resp.statusCode}');
        debugPrint('📥 [_getBackendTemplate] body:   ${resp.body}');
      }

      if (resp.statusCode != 200) {
        if (kDebugMode) {
          if (resp.statusCode == 404) {
            debugPrint('ℹ️  [_getBackendTemplate] No mode-3 template found '
                'for facultyId="$facultyId", hasLab=$hasLab.');
          } else {
            debugPrint('⚠️  [_getBackendTemplate] Unexpected status '
                '${resp.statusCode} → returning null');
          }
        }
        return null;
      }

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      if (json['success'] != true || json['data'] == null) {
        if (kDebugMode) {
          debugPrint('❌ [_getBackendTemplate] success=${json['success']}, data=${json['data']} → null');
        }
        return null;
      }

      final data = json['data'] as Map<String, dynamic>;
      final uiCfg = data['ui_config'];
      if (kDebugMode) {
        debugPrint('   [_getBackendTemplate] ui_config: $uiCfg  (${uiCfg?.runtimeType})');
      }

      if (uiCfg is Map<String, dynamic>) {
        final config = PredictionModeConfig.fromJson(uiCfg);
        if (kDebugMode) {
          debugPrint('✅ [_getBackendTemplate] Parsed config: $config');
        }
        return config;
      }
      if (uiCfg is Map) {
        final config = PredictionModeConfig.fromJson(Map<String, dynamic>.from(uiCfg));
        if (kDebugMode) {
          debugPrint('✅ [_getBackendTemplate] Parsed config (cast): $config');
        }
        return config;
      }

      if (kDebugMode) {
        debugPrint('⚠️  [_getBackendTemplate] ui_config is null or unexpected type (${uiCfg?.runtimeType}) → null');
      }
      return null;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_getBackendTemplate] Exception: $e\n$st');
      }
      return null;
    }
  }

  // ─── Backend template POST ─────────────────────────────────────────────────

  /// Returns true only when the backend confirms the write (200 or 201).
  Future<bool> _setBackendTemplate({
    required String facultyId,
    required bool hasLab,
    required PredictionModeConfig config,
  }) async {
    if (kDebugMode) {
      debugPrint('\n── [_setBackendTemplate] facultyId="$facultyId", hasLab=$hasLab ──');
      debugPrint('   config: $config');
    }
    try {
      final base = await _resolvePredictionBaseUrl();
      await _enforcePinnedPredictionEndpoint(base);
      final uri = Uri.parse('$base$_backendTemplatePath');

      final total = config.totalWeight;
      if (kDebugMode && total <= 0) {
        debugPrint('❌ [_setBackendTemplate] config.totalWeight=$total — weights will be zeros!');
      }
      final factor = total > 0 ? 100.0 / total : 0.0;
      final weightsPercent = <String, double>{
        'attendance': config.combinedAttendanceWeight * factor,
        'assignments': config.assignmentsWeight * factor,
        'quizzes': config.quizzesWeight * factor,
        'practical': config.practicalWeight * factor,
        'midterm': config.midtermWeight * factor,
      };

      final body = <String, dynamic>{
        'faculty_id': facultyId,
        'has_lab': hasLab,
        'has_practical': hasLab,
        'custom_max_final': config.finalMax,
        'weights_percent': weightsPercent,
        'ui_config': config.toJson(),
      };

      if (kDebugMode) {
        debugPrint('📤 [_setBackendTemplate] POST $uri');
        debugPrint('📤 body: ${jsonEncode(body)}');
      }

      final resp = await http.post(
        uri,
        headers: const {
          'Content-Type': 'application/json',
          'ngrok-skip-browser-warning': 'true',
        },
        body: jsonEncode(body),
      ).timeout(_backendRequestTimeout);

      if (kDebugMode) {
        debugPrint('📥 [_setBackendTemplate] status: ${resp.statusCode}');
        debugPrint('📥 body: ${resp.body}');
      }

      final success = resp.statusCode == 200 || resp.statusCode == 201;
      if (kDebugMode) {
        if (success) {
          debugPrint('✅ [_setBackendTemplate] Template saved successfully.');
        } else {
          debugPrint('❌ [_setBackendTemplate] Unexpected status ${resp.statusCode} — session cache will NOT be updated.');
        }
      }
      return success;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_setBackendTemplate] Exception: $e\n$st');
      }
      return false;
    }
  }

  String _keyForFaculty(String facultyId) => '$_baseKey:$facultyId';
  String _templatesKeyForFaculty(String facultyId) =>
      '$_templatesKey:$facultyId';

  RealtimeChannel _ensureBroadcastChannel(String facultyId) {
    final existing = _broadcastChannels[facultyId];
    if (existing != null) {
      if (kDebugMode) {
        debugPrint('📡 [_ensureBroadcastChannel] Reusing existing channel for facultyId="$facultyId"');
      }
      return existing;
    }
    if (kDebugMode) {
      debugPrint('📡 [_ensureBroadcastChannel] Creating new channel for facultyId="$facultyId"');
    }
    final ch =
    _supabase.channel('mode3_templates_broadcast:$facultyId').subscribe();
    _broadcastChannels[facultyId] = ch;
    return ch;
  }

  // ─── Supabase remote template (stored mode only) ───────────────────────────

  Future<PredictionModeConfig?> _getRemoteTemplate({
    required String facultyId,
    required bool hasLab,
  }) async {
    if (ephemeralTemplates) {
      if (kDebugMode) {
        debugPrint('ℹ️  [_getRemoteTemplate] ephemeralTemplates=true — skipping Supabase fetch.');
      }
      return null;
    }
    if (kDebugMode) {
      debugPrint('── [_getRemoteTemplate] Supabase fetch: facultyId="$facultyId", hasLab=$hasLab');
    }
    try {
      final row = await _supabase
          .from(remoteTemplatesTable)
          .select('config')
          .eq('faculty_id', facultyId)
          .eq('has_lab', hasLab)
          .maybeSingle();

      if (kDebugMode) {
        debugPrint('   [_getRemoteTemplate] row: $row');
      }

      final configJson = row?['config'];
      if (configJson == null) {
        if (kDebugMode) {
          debugPrint('ℹ️  [_getRemoteTemplate] No row found for facultyId="$facultyId", hasLab=$hasLab');
        }
        return null;
      }

      if (configJson is Map<String, dynamic>) {
        final config = PredictionModeConfig.fromJson(configJson);
        if (kDebugMode) debugPrint('✅ [_getRemoteTemplate] $config');
        return config;
      }
      if (configJson is Map) {
        final config = PredictionModeConfig.fromJson(Map<String, dynamic>.from(configJson));
        if (kDebugMode) debugPrint('✅ [_getRemoteTemplate] (cast) $config');
        return config;
      }

      if (kDebugMode) {
        debugPrint('⚠️  [_getRemoteTemplate] config field has unexpected type ${configJson.runtimeType}');
      }
      return null;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_getRemoteTemplate] Exception: $e\n$st');
      }
      return null;
    }
  }

  Future<void> _upsertRemoteTemplate({
    required String facultyId,
    required bool hasLab,
    required PredictionModeConfig config,
  }) async {
    if (ephemeralTemplates) return;
    if (kDebugMode) {
      debugPrint('── [_upsertRemoteTemplate] Upserting: facultyId="$facultyId", hasLab=$hasLab, config=$config');
    }
    try {
      await _supabase.from(remoteTemplatesTable).upsert(
        {
          'faculty_id': facultyId,
          'has_lab': hasLab,
          'config': config.toJson(),
          'updated_at': DateTime.now().toIso8601String(),
        },
        onConflict: 'faculty_id,has_lab',
      );
      if (kDebugMode) {
        debugPrint('✅ [_upsertRemoteTemplate] Upsert succeeded.');
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_upsertRemoteTemplate] Exception: $e\n$st');
      }
      rethrow;
    }
  }

  /// Persists templates to local SecureStorage (stored mode only).
  Future<void> _cacheTemplates({
    required String facultyId,
    PredictionModeConfig? withLab,
    PredictionModeConfig? noLab,
  }) async {
    if (ephemeralTemplates) {
      if (kDebugMode) {
        debugPrint('ℹ️  [_cacheTemplates] ephemeralTemplates=true — skip local cache write.');
      }
      return;
    }
    if (kDebugMode) {
      debugPrint('── [_cacheTemplates] Writing to SecureStorage: facultyId="$facultyId", withLab=$withLab, noLab=$noLab');
    }
    try {
      final raw = await SecureStorageService.getString(_templatesKeyForFaculty(facultyId));
      Map<String, dynamic> existing = {};
      if (raw != null && raw.isNotEmpty) {
        try {
          existing = jsonDecode(raw) as Map<String, dynamic>;
        } catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️  [_cacheTemplates] Failed to parse existing cache JSON: $e — starting fresh.');
          }
          existing = {};
        }
      }

      if (withLab != null) existing['withLab'] = withLab.toJson();
      if (noLab != null) existing['noLab'] = noLab.toJson();

      await SecureStorageService.setString(
        _templatesKeyForFaculty(facultyId),
        jsonEncode(existing),
      );
      if (kDebugMode) {
        debugPrint('✅ [_cacheTemplates] Local cache written: ${jsonEncode(existing)}');
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [_cacheTemplates] Exception: $e\n$st');
      }
    }
  }

  // ─── Per-course settings (SecureStorage) ──────────────────────────────────

  Future<Map<String, CoursePredictionSettings>> loadForFaculty(
      String facultyId) async {
    if (kDebugMode) {
      debugPrint('── [loadForFaculty] Loading course settings for facultyId="$facultyId"');
    }
    final raw = await SecureStorageService.getString(_keyForFaculty(facultyId));
    if (raw == null || raw.isEmpty) {
      if (kDebugMode) {
        debugPrint('ℹ️  [loadForFaculty] No stored settings found — returning empty map.');
      }
      return {};
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = decoded.map((courseId, value) {
        final map = value as Map<String, dynamic>;
        return MapEntry(courseId, CoursePredictionSettings.fromJson(map));
      });
      if (kDebugMode) {
        debugPrint('✅ [loadForFaculty] Loaded ${result.length} course setting(s): ${result.keys.toList()}');
      }
      return result;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ [loadForFaculty] Parse error: $e\n$st');
      }
      return {};
    }
  }

  Future<void> saveForFaculty(
      String facultyId,
      Map<String, CoursePredictionSettings> settings,
      ) async {
    if (kDebugMode) {
      debugPrint('── [saveForFaculty] Saving ${settings.length} course setting(s) for facultyId="$facultyId"');
    }
    final encoded = jsonEncode(
      settings.map((key, value) => MapEntry(key, value.toJson())),
    );
    await SecureStorageService.setString(_keyForFaculty(facultyId), encoded);
    if (kDebugMode) {
      debugPrint('✅ [saveForFaculty] Saved.');
    }
  }

  Future<CoursePredictionSettings?> getCourseSettings(
      String facultyId,
      String courseId,
      ) async {
    final all = await loadForFaculty(facultyId);
    final result = all[courseId];
    if (kDebugMode) {
      if (result != null) {
        debugPrint('✅ [getCourseSettings] Found settings for courseId="$courseId": $result');
      } else {
        debugPrint('ℹ️  [getCourseSettings] No settings found for courseId="$courseId"');
      }
    }
    return result;
  }

  Future<void> upsertCourseSettings(
      String facultyId,
      CoursePredictionSettings settings,
      ) async {
    if (kDebugMode) {
      debugPrint('── [upsertCourseSettings] courseId="${settings.courseId}", mode=${settings.mode}');
    }
    final all = await loadForFaculty(facultyId);
    all[settings.courseId] = settings;
    await saveForFaculty(facultyId, all);
    if (kDebugMode) {
      debugPrint('✅ [upsertCourseSettings] Done.');
    }
  }

  // ─── Global templates ──────────────────────────────────────────────────────

  Future<PredictionModeConfig> getWeightsWithLab(String facultyId) async {
    if (kDebugMode) {
      debugPrint('\n━━━ [getWeightsWithLab] facultyId="$facultyId" ━━━');
    }

    final session = getSessionTemplate(facultyId: facultyId, hasLab: true);
    if (session != null) {
      if (kDebugMode) debugPrint('✅ [getWeightsWithLab] Returning session cache: $session');
      return session;
    }

    if (ephemeralTemplates) {
      final backend = await _getBackendTemplate(facultyId: facultyId, hasLab: true);
      if (backend != null) {
        applyTemplateFromBroadcast(facultyId: facultyId, hasLab: true, config: backend);
        if (kDebugMode) debugPrint('✅ [getWeightsWithLab] Returning backend template: $backend');
        return backend;
      }
      if (kDebugMode) {
        debugPrint('ℹ️  [getWeightsWithLab] No backend template — returning default: $defaultWeightsWithLab');
      }
      return defaultWeightsWithLab;
    }

    // Stored mode.
    final remote = await _getRemoteTemplate(facultyId: facultyId, hasLab: true);
    if (remote != null) {
      await _cacheTemplates(facultyId: facultyId, withLab: remote);
      if (kDebugMode) debugPrint('✅ [getWeightsWithLab] Returning Supabase remote: $remote');
      return remote;
    }

    // Local cache fallback.
    final raw = await SecureStorageService.getString(_templatesKeyForFaculty(facultyId));
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final withLab = decoded['withLab'] as Map<String, dynamic>?;
        if (withLab != null) {
          final config = PredictionModeConfig.fromJson(withLab);
          if (kDebugMode) debugPrint('✅ [getWeightsWithLab] Returning local cache: $config');
          return config;
        }
      } catch (e) {
        if (kDebugMode) debugPrint('⚠️  [getWeightsWithLab] Local cache parse error: $e');
      }
    }

    if (kDebugMode) {
      debugPrint('ℹ️  [getWeightsWithLab] All sources exhausted — returning default: $defaultWeightsWithLab');
    }
    return defaultWeightsWithLab;
  }

  Future<PredictionModeConfig> getWeightsNoLab(String facultyId) async {
    if (kDebugMode) {
      debugPrint('\n━━━ [getWeightsNoLab] facultyId="$facultyId" ━━━');
    }

    final session = getSessionTemplate(facultyId: facultyId, hasLab: false);
    if (session != null) {
      if (kDebugMode) debugPrint('✅ [getWeightsNoLab] Returning session cache: $session');
      return session;
    }

    if (ephemeralTemplates) {
      final backend = await _getBackendTemplate(facultyId: facultyId, hasLab: false);
      if (backend != null) {
        applyTemplateFromBroadcast(facultyId: facultyId, hasLab: false, config: backend);
        if (kDebugMode) debugPrint('✅ [getWeightsNoLab] Returning backend template: $backend');
        return backend;
      }
      if (kDebugMode) {
        debugPrint('ℹ️  [getWeightsNoLab] No backend template — returning default: $defaultWeightsNoLab');
      }
      return defaultWeightsNoLab;
    }

    // Stored mode.
    final remote = await _getRemoteTemplate(facultyId: facultyId, hasLab: false);
    if (remote != null) {
      await _cacheTemplates(facultyId: facultyId, noLab: remote);
      if (kDebugMode) debugPrint('✅ [getWeightsNoLab] Returning Supabase remote: $remote');
      return remote;
    }

    // Local cache fallback.
    final raw = await SecureStorageService.getString(_templatesKeyForFaculty(facultyId));
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final noLab = decoded['noLab'] as Map<String, dynamic>?;
        if (noLab != null) {
          final config = PredictionModeConfig.fromJson(noLab);
          if (kDebugMode) debugPrint('✅ [getWeightsNoLab] Returning local cache: $config');
          return config;
        }
      } catch (e) {
        if (kDebugMode) debugPrint('⚠️  [getWeightsNoLab] Local cache parse error: $e');
      }
    }

    if (kDebugMode) {
      debugPrint('ℹ️  [getWeightsNoLab] All sources exhausted — returning default: $defaultWeightsNoLab');
    }
    return defaultWeightsNoLab;
  }

  // ─── saveWeightsWithLab ────────────────────────────────────────────────────

  /// Saves a "with-lab" template.
  /// Session cache and broadcast are updated ONLY after the backend confirms success.
  Future<void> saveWeightsWithLab(
      String facultyId, PredictionModeConfig config) async {
    if (kDebugMode) {
      debugPrint('\n━━━ [saveWeightsWithLab] facultyId="$facultyId" ━━━');
      debugPrint('   config: $config');
    }

    if (ephemeralTemplates) {
      final ok = await _setBackendTemplate(
          facultyId: facultyId, hasLab: true, config: config);

      if (ok) {
        // ✅ Backend confirmed — update session cache first
        applyTemplateFromBroadcast(
            facultyId: facultyId, hasLab: true, config: config);
        if (kDebugMode) {
          debugPrint('✅ [saveWeightsWithLab] Backend confirmed — session cache updated.');
        }
        // ✅ Only broadcast after successful save
        try {
          final ch = _ensureBroadcastChannel(facultyId);
          await ch.sendBroadcastMessage(
            event: broadcastEventTemplateUpdated,
            payload: {'faculty_id': facultyId, 'has_lab': true},
          );
          if (kDebugMode) {
            debugPrint('📡 [saveWeightsWithLab] Realtime broadcast sent.');
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️  [saveWeightsWithLab] Realtime broadcast FAILED: $e. '
                'Connected students will NOT receive a live refresh notification.');
          }
        }
      } else {
        // ❌ Backend failed — do NOT update cache or broadcast
        if (kDebugMode) {
          debugPrint('❌ [saveWeightsWithLab] Backend write FAILED — '
              'session cache NOT updated, broadcast SKIPPED. '
              'Students will continue using the previous template.');
        }
      }
      return;
    }

    // Stored mode.
    await _cacheTemplates(facultyId: facultyId, withLab: config);
    applyTemplateFromBroadcast(facultyId: facultyId, hasLab: true, config: config);
    try {
      await _upsertRemoteTemplate(facultyId: facultyId, hasLab: true, config: config);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️  [saveWeightsWithLab] Supabase upsert failed: $e — local cache still updated.');
      }
    }
  }

  // ─── saveWeightsNoLab ──────────────────────────────────────────────────────

  /// Saves a "no-lab" template.
  /// Session cache and broadcast are updated ONLY after the backend confirms success.
  Future<void> saveWeightsNoLab(
      String facultyId, PredictionModeConfig config) async {
    if (kDebugMode) {
      debugPrint('\n━━━ [saveWeightsNoLab] facultyId="$facultyId" ━━━');
      debugPrint('   config: $config');
    }

    if (ephemeralTemplates) {
      final ok = await _setBackendTemplate(
          facultyId: facultyId, hasLab: false, config: config);

      if (ok) {
        // ✅ Backend confirmed — update session cache first
        applyTemplateFromBroadcast(
            facultyId: facultyId, hasLab: false, config: config);
        if (kDebugMode) {
          debugPrint('✅ [saveWeightsNoLab] Backend confirmed — session cache updated.');
        }
        // ✅ Only broadcast after successful save
        try {
          final ch = _ensureBroadcastChannel(facultyId);
          await ch.sendBroadcastMessage(
            event: broadcastEventTemplateUpdated,
            payload: {'faculty_id': facultyId, 'has_lab': false},
          );
          if (kDebugMode) {
            debugPrint('📡 [saveWeightsNoLab] Realtime broadcast sent.');
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️  [saveWeightsNoLab] Realtime broadcast FAILED: $e. '
                'Connected students will NOT receive a live refresh notification.');
          }
        }
      } else {
        // ❌ Backend failed — do NOT update cache or broadcast
        if (kDebugMode) {
          debugPrint('❌ [saveWeightsNoLab] Backend write FAILED — '
              'session cache NOT updated, broadcast SKIPPED. '
              'Students will continue using the previous template.');
        }
      }
      return;
    }

    // Stored mode.
    await _cacheTemplates(facultyId: facultyId, noLab: config);
    applyTemplateFromBroadcast(facultyId: facultyId, hasLab: false, config: config);
    try {
      await _upsertRemoteTemplate(facultyId: facultyId, hasLab: false, config: config);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️  [saveWeightsNoLab] Supabase upsert failed: $e — local cache still updated.');
      }
    }
  }

  Future<PredictionModeConfig> getConfigForFaculty(
      String facultyId, bool hasLab) async {
    if (kDebugMode) {
      debugPrint('── [getConfigForFaculty] facultyId="$facultyId", hasLab=$hasLab');
    }
    return hasLab
        ? getWeightsWithLab(facultyId)
        : getWeightsNoLab(facultyId);
  }

  Future<PredictionModeConfig?> getCustomTemplateIfSet(
      String facultyId, bool hasLab) async {
    if (kDebugMode) {
      debugPrint('── [getCustomTemplateIfSet] facultyId="$facultyId", hasLab=$hasLab');
    }

    final session = getSessionTemplate(facultyId: facultyId, hasLab: hasLab);
    if (session != null) {
      if (kDebugMode) debugPrint('✅ [getCustomTemplateIfSet] Session cache hit: $session');
      return session;
    }

    if (ephemeralTemplates) {
      final key = _sessionKey(facultyId, hasLab);
      final now = DateTime.now();
      final cooldownUntil = _templateNullCooldownUntil[key];
      if (cooldownUntil != null && now.isBefore(cooldownUntil)) {
        if (kDebugMode) {
          final remaining = cooldownUntil.difference(now).inSeconds;
          debugPrint(
            '⏳ [getCustomTemplateIfSet] Cooldown active for key="$key" '
            '(${remaining}s left) — skipping backend fetch.',
          );
        }
        return null;
      }

      final existingInFlight = _inFlightTemplateFetch[key];
      if (existingInFlight != null) {
        if (kDebugMode) {
          debugPrint(
            '⏳ [getCustomTemplateIfSet] Awaiting in-flight template fetch for key="$key".',
          );
        }
        return await existingInFlight;
      }

      final future = () async {
        final backend =
            await _getBackendTemplate(facultyId: facultyId, hasLab: hasLab);
        if (backend != null) {
          _templateNullCooldownUntil.remove(key);
          applyTemplateFromBroadcast(
              facultyId: facultyId, hasLab: hasLab, config: backend);
          if (kDebugMode) {
            debugPrint('✅ [getCustomTemplateIfSet] Backend template: $backend');
          }
          return backend;
        }
        _templateNullCooldownUntil[key] =
            DateTime.now().add(_nullTemplateCooldown);
        if (kDebugMode) {
          debugPrint('ℹ️  [getCustomTemplateIfSet] No template found — dashboard should use standard Mode 1/2.');
        }
        return null;
      }();

      _inFlightTemplateFetch[key] = future;
      final backend = await future;
      _inFlightTemplateFetch.remove(key);
      if (backend != null) {
        return backend;
      }
      return null;
    }

    final remote = await _getRemoteTemplate(facultyId: facultyId, hasLab: hasLab);
    if (kDebugMode) {
      debugPrint('   [getCustomTemplateIfSet] Supabase result: $remote');
    }
    return remote;
  }
}