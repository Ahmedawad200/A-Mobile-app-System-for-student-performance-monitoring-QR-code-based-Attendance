import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../Keys constants.dart';
import '../shared/security/security_guard.dart';

class AddPersonResult {
  final bool isSuccess;
  final String? error;
  final bool isServerError;

  AddPersonResult({
    required this.isSuccess,
    this.error,
    this.isServerError = false,
  });
}

class FaceRecognitionResult {
  final bool isMatch;
  final String? error;
  final bool isServerError;
  final bool isWrongPerson;
  final bool isFreeTierDisabled;

  FaceRecognitionResult({
    required this.isMatch,
    this.error,
    this.isServerError = false,
    this.isWrongPerson = false,
    this.isFreeTierDisabled = false,
  });
}

class FaceRecognitionService {
  static const String _baseUrl = faceRecognitionBaseUrl;
  static DateTime? _lastRecognizeHealthCheckAt;
  static bool _lastRecognizeHealthCheckOk = false;
  static bool _runtimeFreeTierDisabled = false;

  static const double _matchThreshold = 0.6;
  static const Duration _addPersonTimeout = Duration(seconds: 60);
  static const Duration _recognizeTimeout = Duration(seconds: 35);
  static const int _maxUploadAttempts = 4;

  static Map<String, String> get _headers {
    final headers = <String, String>{
      'ngrok-skip-browser-warning': 'true',
      'Connection': 'close',
    };
    if (faceApiBearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $faceApiBearerToken';
    }
    return headers;
  }

  Future<bool> _ensurePinnedFaceHost() {
    return SecurityGuard.verifyPinnedHost(
      baseUrl: _baseUrl,
      sha256Pin: faceApiSha256Pin,
    );
  }

  Future<bool> checkHealth() async {
    if (!SecurityGuard.isEndpointAllowed(_baseUrl)) {
      return false;
    }
    if (!await _ensurePinnedFaceHost()) {
      return false;
    }
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/health'), headers: _headers)
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<AddPersonResult> addPerson({
    required String studentName,
    required List<File> imageFiles,
  }) async {
    if (!SecurityGuard.isEndpointAllowed(_baseUrl)) {
      return AddPersonResult(
        isSuccess: false,
        error: 'Blocked face API endpoint by security policy.',
        isServerError: true,
      );
    }
    if (!await _ensurePinnedFaceHost()) {
      return AddPersonResult(
        isSuccess: false,
        error: 'Face API pinning verification failed.',
        isServerError: true,
      );
    }
    final preflightOk = await _runAddPersonPreflightHealthCheck();
    if (!preflightOk) {
      return AddPersonResult(
        isSuccess: false,
        error:
            'Health check failed before registration. Please verify network/server.',
        isServerError: true,
      );
    }
    for (int i = 0; i < imageFiles.length; i++) {
      final file = imageFiles[i];

      final exists = await file.exists();
      if (!exists) {
        return AddPersonResult(
          isSuccess: false,
          error:
              'Could not read captured image ${i + 1}.\nPlease retake the photo and try again.',
          isServerError: false,
        );
      }

      final fileSize = await file.length();

      if (fileSize < 1000) {
        return AddPersonResult(
          isSuccess: false,
          error:
              'Captured image ${i + 1} appears invalid.\nMake sure your full face is visible with good lighting, then retake it.',
          isServerError: false,
        );
      }
    }

    try {
      final response = await _sendMultipartWithRetry(
        buildRequest: () => _buildAddPersonRequest(
          studentName: studentName,
          imageFiles: imageFiles,
        ),
        timeout: _addPersonTimeout,
      );

      if (response.statusCode == 404 ||
          response.body.contains('offline') ||
          response.body.contains('ngrok') ||
          response.body.contains('ERR_NGROK')) {
        return AddPersonResult(
          isSuccess: false,
          error:
              'Face verification server is currently offline.\nPlease try again shortly or contact your instructor.',
          isServerError: true,
        );
      }

      if (response.statusCode == 500) {
        return AddPersonResult(
          isSuccess: false,
          error:
              'Server encountered an internal error.\nPlease wait a moment and try again.',
          isServerError: true,
        );
      }

      if (response.statusCode != 200) {
        return AddPersonResult(
          isSuccess: false,
          error: _formatServerError(
            context: 'add_person failed',
            response: response,
          ),
          isServerError: true,
        );
      }

      final body = response.body.toLowerCase();
      if (body.contains('no face') || body.contains('face not detected')) {
        return AddPersonResult(
          isSuccess: false,
          error:
              'No face detected in one of the photos.\nKeep your full face inside the frame, remove heavy shadows, then retake.',
          isServerError: false,
        );
      }

      return AddPersonResult(isSuccess: true);
    } catch (e) {
      _logException('add_person exception', e);
      if (_isTransientNetworkError(e) && imageFiles.isNotEmpty) {
        final fallback = await _tryAddPersonWithSingleImageField(
          studentName: studentName,
          imageFile: imageFiles.first,
        );
        if (fallback.isSuccess) {
          return fallback;
        }
      }
      return _handleNetworkExceptionForAddPerson(e);
    }
  }

  Future<FaceRecognitionResult> recognize({
    required String studentName,
    required File imageFile,
  }) async {
    if (faceApiFreeMode || _runtimeFreeTierDisabled) {
      return FaceRecognitionResult(
        isMatch: false,
        isServerError: true,
        isFreeTierDisabled: true,
        error:
            'Online face recognition is disabled on free tier. Switching to offline mode.',
      );
    }
    if (!SecurityGuard.isEndpointAllowed(_baseUrl)) {
      return FaceRecognitionResult(
        isMatch: false,
        error: 'Blocked face API endpoint by security policy.',
        isServerError: true,
      );
    }
    if (!await _ensurePinnedFaceHost()) {
      return FaceRecognitionResult(
        isMatch: false,
        error: 'Face API pinning verification failed.',
        isServerError: true,
      );
    }
    try {
      final preflightOk = await _runRecognizePreflightHealthCheck();
      if (!preflightOk) {
        debugPrint(
          'recognize preflight failed, continuing to /recognize request...',
        );
      }
      final exists = await imageFile.exists();
      if (!exists) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'Could not read the captured image.\nPlease keep still and try again.',
          isServerError: false,
        );
      }

      final response = await _sendMultipartWithRetry(
        buildRequest: () => _buildRecognizeRequest(
          studentName: studentName,
          imageFile: imageFile,
        ),
        timeout: _recognizeTimeout,
      );

      if (response.statusCode == 400 &&
          response.body.toLowerCase().contains('image')) {
        final fallback = await _tryRecognizeWithSingleImageField(
          studentName: studentName,
          imageFile: imageFile,
        );
        if (fallback != null) {
          return fallback;
        }
      }

      if (response.statusCode == 404 ||
          response.body.contains('offline') ||
          response.body.contains('ngrok') ||
          response.body.contains('ERR_NGROK')) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'Face verification server is currently offline.\nPlease check internet connection and try again shortly.',
          isServerError: true,
        );
      }

      if (response.statusCode == 500) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'Server encountered an internal error.\nPlease wait a moment and try again.',
          isServerError: true,
        );
      }

      if (response.statusCode == 503 &&
          response.body
              .toLowerCase()
              .contains('face_recognition_temporarily_disabled_on_free_tier')) {
        _runtimeFreeTierDisabled = true;
        return FaceRecognitionResult(
          isMatch: false,
          isFreeTierDisabled: true,
          error:
              'Face recognition is temporarily disabled on the free server tier.\nPlease use Offline Mode now, or upgrade/wake the backend service.',
          isServerError: true,
        );
      }

      if (response.statusCode != 200) {
        return FaceRecognitionResult(
          isMatch: false,
          error: _formatServerError(
            context: 'recognize failed',
            response: response,
          ),
          isServerError: true,
        );
      }

      final data = jsonDecode(response.body);

      if (data['results'] == null || (data['results'] as List).isEmpty) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'No face detected.\nKeep your full face inside the frame with good lighting and try again.',
          isServerError: false,
        );
      }

      final result = data['results'][0];
      final identity = result['identity']?.toString() ?? 'unknown';
      final distance = (result['distance'] as num?)?.toDouble() ?? 1.0;

      final isKnownPerson = identity.toLowerCase() != 'unknown';
      final isCorrectPerson =
          identity.toLowerCase() == studentName.toLowerCase();
      final isWithinThreshold = distance < _matchThreshold;

      if (!isKnownPerson) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'Face not registered for this account.\nPlease register your face first, then retry verification.',
          isServerError: false,
        );
      }

      if (!isCorrectPerson) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'Identity mismatch detected.\nThis face does not match the logged-in account.',
          isServerError: false,
          isWrongPerson: true,
        );
      }

      if (!isWithinThreshold) {
        return FaceRecognitionResult(
          isMatch: false,
          error:
              'Could not verify your face with enough confidence.\nLook straight at the camera, hold still, and ensure good lighting.',
          isServerError: false,
        );
      }

      return FaceRecognitionResult(isMatch: true);
    } catch (e) {
      _logException('recognize exception', e);
      if (_isTransientNetworkError(e)) {
        final fallback = await _tryRecognizeWithSingleImageField(
          studentName: studentName,
          imageFile: imageFile,
        );
        if (fallback != null) {
          return fallback;
        }
      }
      return _handleNetworkExceptionForRecognize(e);
    }
  }

  AddPersonResult _handleNetworkExceptionForAddPerson(Object e) {
    final errorStr = e.toString().toLowerCase();
    if (errorStr.contains('socketexception') ||
        errorStr.contains('connection refused') ||
        errorStr.contains('failed host lookup') ||
        errorStr.contains('network')) {
      return AddPersonResult(
        isSuccess: false,
        error:
            'No internet connection.\nPlease connect to Wi-Fi or mobile data, then try again.',
        isServerError: true,
      );
    }
    if (errorStr.contains('timeout') || errorStr.contains('timed out')) {
      return AddPersonResult(
        isSuccess: false,
        error:
            'Connection timed out.\n${e.toString()}',
        isServerError: true,
      );
    }
    return AddPersonResult(
      isSuccess: false,
      error: 'Unexpected error during face registration.\n${e.toString()}',
      isServerError: true,
    );
  }

  FaceRecognitionResult _handleNetworkExceptionForRecognize(Object e) {
    final errorStr = e.toString().toLowerCase();
    if (errorStr.contains('socketexception') ||
        errorStr.contains('connection refused') ||
        errorStr.contains('failed host lookup') ||
        errorStr.contains('network')) {
      return FaceRecognitionResult(
        isMatch: false,
        error:
            'No internet connection.\nPlease connect to Wi-Fi or mobile data, then try again.',
        isServerError: true,
      );
    }
    if (errorStr.contains('timeout') || errorStr.contains('timed out')) {
      return FaceRecognitionResult(
        isMatch: false,
        error:
            'Connection timed out.\n${e.toString()}',
        isServerError: true,
      );
    }
    return FaceRecognitionResult(
      isMatch: false,
      error: 'Unexpected error during face verification.\n${e.toString()}',
      isServerError: true,
    );
  }

  String _formatServerError({
    required String context,
    required http.Response response,
  }) {
    final message =
        '$context | statusCode: ${response.statusCode} | body: ${response.body}';
    debugPrint(message);
    return message;
  }

  void _logException(String context, Object error) {
    debugPrint('$context | exception: ${error.toString()}');
  }

  Future<http.MultipartRequest> _buildAddPersonRequest({
    required String studentName,
    required List<File> imageFiles,
    String imageFieldName = 'images',
    bool firstImageOnly = false,
  }) async {
    const addPersonPath = '/add_person';
    final endpointUrl = '${_baseUrl.replaceAll(RegExp(r"/+$"), "")}$addPersonPath';
    debugPrint('add_person endpoint URL: $endpointUrl');
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(endpointUrl),
    );
    request.headers.addAll(_headers);
    request.fields['name'] = studentName;

    final filesToSend = firstImageOnly ? <File>[imageFiles.first] : imageFiles;
    for (int i = 0; i < filesToSend.length; i++) {
      final multipartFile = await http.MultipartFile.fromPath(
        imageFieldName,
        filesToSend[i].path,
        contentType: http.MediaType('image', 'jpeg'),
      );
      request.files.add(multipartFile);
    }

    return request;
  }

  Future<http.MultipartRequest> _buildRecognizeRequest({
    required String studentName,
    required File imageFile,
    String imageFieldName = 'images',
  }) async {
    const recognizePath = '/recognize';
    final endpointUrl = '${_baseUrl.replaceAll(RegExp(r"/+$"), "")}$recognizePath';
    debugPrint('recognize endpoint URL: $endpointUrl');
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(endpointUrl),
    );
    request.headers.addAll(_headers);
    request.fields['name'] = studentName;
    request.files.add(
      await http.MultipartFile.fromPath(
        imageFieldName,
        imageFile.path,
        contentType: http.MediaType('image', 'jpeg'),
      ),
    );
    return request;
  }

  Future<http.Response> _sendMultipartWithRetry({
    required Future<http.MultipartRequest> Function() buildRequest,
    required Duration timeout,
  }) async {
    Object? lastError;
    for (int attempt = 1; attempt <= _maxUploadAttempts; attempt++) {
      try {
        final request = await buildRequest();
        final streamedResponse = await request.send().timeout(timeout);
        return http.Response.fromStream(streamedResponse);
      } catch (e) {
        lastError = e;
        final isTransient = _isTransientNetworkError(e);
        final hasAttemptsLeft = attempt < _maxUploadAttempts;
        if (!isTransient || !hasAttemptsLeft) {
          rethrow;
        }
        final backoffSeconds = attempt * 3;
        debugPrint(
          'Retrying face API upload in ${backoffSeconds}s (attempt $attempt failed): ${e.toString()}',
        );
        await Future.delayed(Duration(seconds: backoffSeconds));
      }
    }
    throw lastError ??
        StateError('Unknown upload error while contacting face API.');
  }

  bool _isTransientNetworkError(Object e) {
    if (e is TimeoutException) return true;
    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('socketexception') ||
        errorStr.contains('clientexception') ||
        errorStr.contains('connection reset') ||
        errorStr.contains('connection closed') ||
        errorStr.contains('network');
  }

  Future<bool> _runAddPersonPreflightHealthCheck() async {
    try {
      final uri = Uri.parse('$_baseUrl/health');
      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      debugPrint(
        'add_person preflight health | statusCode: ${response.statusCode} | body: ${response.body}',
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint(
        'add_person preflight health exception: ${e.toString()}',
      );
      return false;
    }
  }

  Future<bool> _runRecognizePreflightHealthCheck() async {
    final now = DateTime.now();
    final last = _lastRecognizeHealthCheckAt;
    if (last != null &&
        now.difference(last) < const Duration(seconds: 20)) {
      return _lastRecognizeHealthCheckOk;
    }
    try {
      final uri = Uri.parse('$_baseUrl/health');
      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      _lastRecognizeHealthCheckAt = now;
      _lastRecognizeHealthCheckOk = response.statusCode == 200;
      debugPrint(
        'recognize preflight health | statusCode: ${response.statusCode} | body: ${response.body}',
      );
      return _lastRecognizeHealthCheckOk;
    } catch (e) {
      _lastRecognizeHealthCheckAt = now;
      _lastRecognizeHealthCheckOk = false;
      debugPrint(
        'recognize preflight health exception: ${e.toString()}',
      );
      return false;
    }
  }

  Future<FaceRecognitionResult?> _tryRecognizeWithSingleImageField({
    required String studentName,
    required File imageFile,
  }) async {
    try {
      debugPrint('Falling back to recognize payload (field: image).');
      final response = await _sendMultipartWithRetry(
        buildRequest: () => _buildRecognizeRequest(
          studentName: studentName,
          imageFile: imageFile,
          imageFieldName: 'image',
        ),
        timeout: _recognizeTimeout,
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['results'] != null && (data['results'] as List).isNotEmpty) {
          final result = data['results'][0];
          final identity = result['identity']?.toString() ?? 'unknown';
          final distance = (result['distance'] as num?)?.toDouble() ?? 1.0;
          final isKnownPerson = identity.toLowerCase() != 'unknown';
          final isCorrectPerson =
              identity.toLowerCase() == studentName.toLowerCase();
          final isWithinThreshold = distance < _matchThreshold;
          if (isKnownPerson && isCorrectPerson && isWithinThreshold) {
            return FaceRecognitionResult(isMatch: true);
          }
          return FaceRecognitionResult(
            isMatch: false,
            error: 'Face verification failed after fallback upload.',
            isServerError: false,
            isWrongPerson: isKnownPerson && !isCorrectPerson,
          );
        }
      }
      if (response.statusCode == 503 &&
          response.body
              .toLowerCase()
              .contains('face_recognition_temporarily_disabled_on_free_tier')) {
        _runtimeFreeTierDisabled = true;
        return FaceRecognitionResult(
          isMatch: false,
          isServerError: true,
          isFreeTierDisabled: true,
          error:
              'Online face recognition is disabled on free tier. Switching to offline mode.',
        );
      }
      return FaceRecognitionResult(
        isMatch: false,
        error: _formatServerError(
          context: 'recognize fallback failed',
          response: response,
        ),
        isServerError: true,
      );
    } catch (e) {
      _logException('recognize fallback exception', e);
      return null;
    }
  }

  Future<AddPersonResult> _tryAddPersonWithSingleImageField({
    required String studentName,
    required File imageFile,
  }) async {
    try {
      debugPrint(
        'Falling back to single-image add_person payload (field: image).',
      );
      final response = await _sendMultipartWithRetry(
        buildRequest: () => _buildAddPersonRequest(
          studentName: studentName,
          imageFiles: [imageFile],
          imageFieldName: 'image',
          firstImageOnly: true,
        ),
        timeout: _addPersonTimeout,
      );
      if (response.statusCode == 200) {
        return AddPersonResult(isSuccess: true);
      }
      return AddPersonResult(
        isSuccess: false,
        error: _formatServerError(
          context: 'add_person fallback failed',
          response: response,
        ),
        isServerError: true,
      );
    } catch (e) {
      _logException('add_person fallback exception', e);
      return AddPersonResult(
        isSuccess: false,
        error: e.toString(),
        isServerError: true,
      );
    }
  }
}