// import 'dart:convert';
// import 'dart:io';
// 
// import 'package:flutter/foundation.dart';
// import 'package:http/http.dart' as http;
// 
// import 'face_recognition_config.dart';
// 
// /// Service for face recognition API integration.
// /// Connects to: /health, /recognize, /add_person
// class FaceRecognitionService {
//    FaceRecognitionService({
//      String? baseUrl,
//    }) : _baseUrl = (baseUrl ?? FaceRecognitionConfig.baseUrl)
//              .replaceAll(RegExp(r'/$'), '');
//    final String _baseUrl;
//    /// Headers for ngrok free tier (avoids browser warning page)
//    Map<String, String> get _headers => {
//          'Accept': 'application/json',
//          'ngrok-skip-browser-warning': 'true',
//        };
//    /// Check if the face recognition API is available.
//    Future<FaceRecognitionHealthResult> checkHealth() async {
//      try {
//        final uri = Uri.parse('$_baseUrl/health');
//        final response = await http
//            .get(uri, headers: _headers)
//            .timeout(const Duration(seconds: 10));
//        if (response.statusCode == 200) {
//          try {
//            final json = jsonDecode(response.body) as Map<String, dynamic>?;
//            final status = json?['status']?.toString() ?? 'ok';
//            return FaceRecognitionHealthResult(success: true, status: status);
//          } catch (_) {
//            return FaceRecognitionHealthResult(success: true, status: 'ok');
//          }
//        }
//        return FaceRecognitionHealthResult(
//          success: false,
//          errorMessage: _mapStatusCodeToMessage(response.statusCode),
//        );
//      } on http.ClientException catch (e) {
//        return FaceRecognitionHealthResult(
//          success: false,
//          errorMessage: 'Unable to reach the face recognition service. '
//              'Please check your internet connection.',
//          rawError: e.message,
//        );
//      } on SocketException catch (e) {
//        return FaceRecognitionHealthResult(
//          success: false,
//          errorMessage: 'No network connection. '
//              'Please connect to the internet and try again.',
//          rawError: e.message,
//        );
//      } catch (e, st) {
//        if (kDebugMode) debugPrint('FaceRecognitionService health error: $e\n$st');
//        return FaceRecognitionHealthResult(
//          success: false,
//          errorMessage: 'An unexpected error occurred. Please try again later.',
//          rawError: e.toString(),
//        );
//      }
//    }
//    /// Verify that the face in [imageFile] matches the registered face for [personId].
//    /// Returns success if the API confirms a match.
//    Future<FaceRecognitionVerifyResult> verifyFace({
//      required File imageFile,
//      required String personId,
//    }) async {
//      try {
//        final uri = Uri.parse('$_baseUrl/recognize').replace(
//          queryParameters: {'person_id': personId},
//        );
//        final request = http.MultipartRequest('POST', uri);
//        request.headers.addAll(_headers);
//        request.files.add(
//          await http.MultipartFile.fromPath('image', imageFile.path),
//        );
//        final streamed = await request.send().timeout(const Duration(seconds: 15));
//        final response = await http.Response.fromStream(streamed);
//        return _parseVerifyResponse(response, personId);
//      } on http.ClientException catch (e) {
//        return FaceRecognitionVerifyResult(
//          success: false,
//          errorMessage: 'Unable to reach the face recognition service. '
//              'Please check your internet connection.',
//          rawError: e.message,
//        );
//      } on SocketException catch (e) {
//        return FaceRecognitionVerifyResult(
//          success: false,
//          errorMessage: 'No network connection. '
//              'Please connect to the internet and try again.',
//          rawError: e.message,
//        );
//      } catch (e, st) {
//        if (kDebugMode) debugPrint('FaceRecognitionService verify error: $e\n$st');
//        return FaceRecognitionVerifyResult(
//          success: false,
//          errorMessage: 'Verification failed. Please try again.',
//          rawError: e.toString(),
//        );
//      }
//    }
//    FaceRecognitionVerifyResult _parseVerifyResponse(
//      http.Response response,
//      String personId,
//    ) {
//      if (response.statusCode == 200) {
//        try {
//          final json = jsonDecode(response.body) as Map<String, dynamic>?;
//          if (json == null) {
//            return FaceRecognitionVerifyResult(
//              success: false,
//              errorMessage: 'Invalid response from server.',
//            );
//          }
//          // Common API response formats
//          final matched = json['matched'] ?? json['match'] ?? json['success'];
//          final confidence = json['confidence'] ?? json['score'];
//          if (matched == true) {
//            return FaceRecognitionVerifyResult(
//              success: true,
//              confidence: confidence is num ? confidence.toDouble() : null,
//            );
//          }
//          if (matched == false) {
//            return FaceRecognitionVerifyResult(
//              success: false,
//              errorMessage: json['message']?.toString() ??
//                  'Face does not match your registered profile. '
//                      'Please ensure you are using your own account.',
//            );
//          }
//          // Fallback: check for person_id match
//          final returnedId = json['person_id'] ?? json['personId'];
//          if (returnedId?.toString() == personId) {
//            return FaceRecognitionVerifyResult(success: true);
//          }
//          return FaceRecognitionVerifyResult(
//            success: false,
//            errorMessage: json['message']?.toString() ??
//                'Face verification failed. Please try again.',
//          );
//        } catch (_) {
//          return FaceRecognitionVerifyResult(
//            success: false,
//            errorMessage: 'Invalid response from server.',
//          );
//        }
//      }
//      return FaceRecognitionVerifyResult(
//        success: false,
//        errorMessage: _mapVerifyStatusCodeToMessage(response.statusCode),
//      );
//    }
//    /// Register a face for [personId] using the image in [imageFile].
//    Future<FaceRecognitionAddPersonResult> addPerson({
//      required File imageFile,
//      required String personId,
//      String? name,
//      String? pose,
//    }) async {
//      try {
//        final uri = Uri.parse('$_baseUrl/add_person');
//        final request = http.MultipartRequest('POST', uri);
//        request.headers.addAll(_headers);
//        request.fields['person_id'] = personId;
//        if (name != null && name.isNotEmpty) {
//          request.fields['name'] = name;
//        }
//        if (pose != null && pose.isNotEmpty) {
//          request.fields['pose'] = pose;
//        }
//        request.files.add(
//          await http.MultipartFile.fromPath('image', imageFile.path),
//        );
//        final streamed = await request.send().timeout(const Duration(seconds: 15));
//        final response = await http.Response.fromStream(streamed);
//        return _parseAddPersonResponse(response);
//      } on http.ClientException catch (e) {
//        return FaceRecognitionAddPersonResult(
//          success: false,
//          errorMessage: 'Unable to reach the face recognition service. '
//              'Please check your internet connection.',
//          rawError: e.message,
//        );
//      } on SocketException catch (e) {
//        return FaceRecognitionAddPersonResult(
//          success: false,
//          errorMessage: 'No network connection. '
//              'Please connect to the internet and try again.',
//          rawError: e.message,
//        );
//      } catch (e, st) {
//        if (kDebugMode) debugPrint('FaceRecognitionService addPerson error: $e\n$st');
//        return FaceRecognitionAddPersonResult(
//          success: false,
//          errorMessage: 'Registration failed. Please try again.',
//          rawError: e.toString(),
//        );
//      }
//    }
//    FaceRecognitionAddPersonResult _parseAddPersonResponse(http.Response response) {
//      if (response.statusCode >= 200 && response.statusCode < 300) {
//        return FaceRecognitionAddPersonResult(success: true);
//      }
//      String message;
//      try {
//        final json = jsonDecode(response.body) as Map<String, dynamic>?;
//        message = json?['message']?.toString() ??
//            json?['error']?.toString() ??
//            _mapStatusCodeToMessage(response.statusCode);
//      } catch (_) {
//        message = _mapStatusCodeToMessage(response.statusCode);
//      }
//      return FaceRecognitionAddPersonResult(
//        success: false,
//        errorMessage: message,
//      );
//    }
//    String _mapStatusCodeToMessage(int code) {
//      switch (code) {
//        case 400:
//          return 'Invalid request. Please try again.';
//        case 401:
//          return 'Authentication required.';
//        case 404:
//          return 'Face recognition service not found.';
//        case 500:
//          return 'Server error. Please try again later.';
//        case 503:
//          return 'Service temporarily unavailable. Please try again later.';
//        default:
//          return 'Request failed. Please try again.';
//      }
//    }
//    String _mapVerifyStatusCodeToMessage(int code) {
//      switch (code) {
//        case 400:
//          return 'Invalid image or no face detected. '
//              'Please ensure your face is clearly visible and centered.';
//        case 401:
//          return 'Authentication required.';
//        case 404:
//          return 'Face not registered. Please register your face in Profile first.';
//        case 500:
//          return 'Verification service error. Please try again later.';
//        case 503:
//          return 'Service temporarily unavailable. Please try again later.';
//        default:
//          return 'Verification failed. Please try again.';
//      }
//    }
//  }
//  class FaceRecognitionHealthResult {
//    final bool success;
//    final String? status;
//    final String? errorMessage;
//    final String? rawError;
//    FaceRecognitionHealthResult({
//      required this.success,
//      this.status,
//      this.errorMessage,
//      this.rawError,
//    });
//  }
//  class FaceRecognitionVerifyResult {
//    final bool success;
//    final double? confidence;
//    final String? errorMessage;
//    final String? rawError;
//    FaceRecognitionVerifyResult({
//      required this.success,
//      this.confidence,
//      this.errorMessage,
//      this.rawError,
//    });
//  }
//  class FaceRecognitionAddPersonResult {
//    final bool success;
//    final String? errorMessage;
//    final String? rawError;
//    FaceRecognitionAddPersonResult({
//      required this.success,
//      this.errorMessage,
//      this.rawError,
//    });
//  }
// 