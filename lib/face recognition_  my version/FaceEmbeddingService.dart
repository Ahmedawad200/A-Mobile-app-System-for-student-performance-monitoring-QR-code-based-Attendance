import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:tflite_flutter/tflite_flutter.dart';
import '../Keys constants.dart';

class FaceEmbeddingService {
  static const String _embeddingKey = 'face_embedding_';
  static const double _defaultMatchThreshold = 0.67;
  static const int _inputSize = 112;

  Interpreter? _interpreter;
  bool _isInitialized = false;

  int _embeddingSize = 128;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: false,
      enableLandmarks: false,
      enableContours: false,
      enableTracking: false,
      minFaceSize: 0.15,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  // ── Initialize TFLite model ───────────────────────────────────────────────

  Future<bool> initialize() async {
    if (_isInitialized) return true;
    try {
      _interpreter = await Interpreter.fromAsset(
        'assets/mobilefacenet.tflite',
        options: InterpreterOptions()..threads = 2,
      );

      final outputShape = _interpreter!.getOutputTensor(0).shape;
      _embeddingSize = outputShape.length >= 2 ? outputShape[1] : outputShape[0];

      debugPrint('[Embedding] ✅ initialize() success — embeddingSize=$_embeddingSize');

      _isInitialized = true;
      return true;
    } catch (e) {
      debugPrint('[Embedding] ❌ initialize() FAILED: $e');
      _isInitialized = false;
      return false;
    }
  }

  // ── Extract embedding from a File ─────────────────────────────────────────

  Future<List<double>?> extractEmbeddingFromFile(File imageFile) async {
    debugPrint('[Embedding] extractEmbeddingFromFile() called — path: ${imageFile.path}');
    debugPrint('[Embedding] File exists: ${await imageFile.exists()}, size: ${await imageFile.length()} bytes');

    if (!_isInitialized) {
      final ok = await initialize();
      if (!ok) return null;
    }

    try {
      // ── 1. Decode raw bytes ───────────────────────────────────────────────
      final bytes = await imageFile.readAsBytes();
      img.Image? rawImage = img.decodeImage(bytes);

      debugPrint('[Embedding] decodeImage result: ${rawImage == null ? "NULL ❌" : "${rawImage.width}x${rawImage.height} ✅"}');

      if (rawImage == null) return null;

      // ── 2. Apply EXIF orientation manually ───────────────────────────────
      img.Image uprightImage = rawImage;
      List<Face> faces = [];

      for (final degrees in [0, 90, 270, 180]) {
        final candidate = degrees == 0
            ? rawImage
            : img.copyRotate(rawImage, angle: degrees);

        final tempFile = File(
          '${imageFile.parent.path}/tmp_rot${degrees}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        try {
          await tempFile.writeAsBytes(img.encodeJpg(candidate));
          final detected = await _faceDetector.processImage(
            InputImage.fromFile(tempFile),
          );

          debugPrint('[Embedding] Rotation $degrees° → faces found: ${detected.length}');

          if (detected.isNotEmpty) {
            faces = detected;
            uprightImage = candidate;
            debugPrint('[Embedding] ✅ Using rotation=$degrees°');
            break;
          }
        } finally {
          try { await tempFile.delete(); } catch (_) {}
        }
      }

      debugPrint('[Embedding] Rotation scan done — uprightImage: ${uprightImage.width}x${uprightImage.height}, faces: ${faces.length}');

      if (faces.isEmpty) {
        debugPrint('[Embedding] ❌ No face found in any rotation — giving up.');
        return null;
      }

      // ── 3. Crop face region from the upright image ────────────────────────
      final face = faces.first;
      final bb = face.boundingBox;

      final x = max(0, bb.left.toInt());
      final y = max(0, bb.top.toInt());
      final w = min(bb.width.toInt(), uprightImage.width - x);
      final h = min(bb.height.toInt(), uprightImage.height - y);

      debugPrint('[Embedding] BoundingBox: left=${bb.left.toInt()} top=${bb.top.toInt()} w=${bb.width.toInt()} h=${bb.height.toInt()}');
      debugPrint('[Embedding] Crop clamped: x=$x y=$y w=$w h=$h');

      if (w <= 0 || h <= 0) {
        debugPrint('[Embedding] ❌ Invalid crop dimensions — w=$w h=$h');
        return null;
      }

      final cropped = img.copyCrop(uprightImage, x: x, y: y, width: w, height: h);

      return _runInference(cropped);
    } catch (e) {
      debugPrint('[Embedding] ❌ extractEmbeddingFromFile error: $e');
      return null;
    }
  }

  // ── Extract embedding from raw bytes (camera frame) ───────────────────────

  Future<List<double>?> extractEmbeddingFromBytes(
      Uint8List imageBytes, {
        Rect? faceRect,
      }) async {
    if (!_isInitialized) {
      final ok = await initialize();
      if (!ok) return null;
    }

    try {
      final rawImage = img.decodeImage(imageBytes);
      if (rawImage == null) return null;

      img.Image faceImage;

      if (faceRect != null) {
        final x = max(0, faceRect.left.toInt());
        final y = max(0, faceRect.top.toInt());
        final w = min(faceRect.width.toInt(), rawImage.width - x);
        final h = min(faceRect.height.toInt(), rawImage.height - y);

        if (w <= 0 || h <= 0) return null;
        faceImage = img.copyCrop(rawImage, x: x, y: y, width: w, height: h);
      } else {
        faceImage = rawImage;
      }

      return _runInference(faceImage);
    } catch (e) {
      return null;
    }
  }

  // ── Run TFLite inference ──────────────────────────────────────────────────

  List<double>? _runInference(img.Image faceImage) {
    try {
      debugPrint('[Embedding] _runInference() — input face: ${faceImage.width}x${faceImage.height}');

      final resized = img.copyResize(
        faceImage,
        width: _inputSize,
        height: _inputSize,
      );

      final input = List.generate(
        1,
            (_) => List.generate(
          _inputSize,
              (y) => List.generate(
            _inputSize,
                (x) {
              final pixel = resized.getPixel(x, y);
              return [
                (pixel.r / 127.5) - 1.0,
                (pixel.g / 127.5) - 1.0,
                (pixel.b / 127.5) - 1.0,
              ];
            },
          ),
        ),
      );

      final output = List.generate(1, (_) => List.filled(_embeddingSize, 0.0));

      _interpreter!.run(input, output);

      debugPrint('[Embedding] Inference done — embedding[0]=${output[0][0].toStringAsFixed(4)}, size=${output[0].length}');

      return _l2Normalize(output[0]);
    } catch (e, stack) {
      debugPrint('[Embedding] ❌ _runInference CRASHED: $e');
      debugPrint('[Embedding] Stack: $stack');
      return null;
    }
  }

  // ── L2 Normalization ──────────────────────────────────────────────────────

  List<double> _l2Normalize(List<double> vector) {
    double norm = 0.0;
    for (final v in vector) {
      norm += v * v;
    }
    norm = sqrt(norm);
    if (norm == 0) return vector;
    return vector.map((v) => v / norm).toList();
  }

  // ── Average multiple embeddings into one robust representation ────────────
  //    Averages all embeddings then re-normalizes the result.
  //    Used to combine embeddings from all 5 registration poses so that
  //    offline verification is more accurate across angles.

  List<double> averageEmbeddings(List<List<double>> embeddings) {
    if (embeddings.isEmpty) return [];
    final size = embeddings.first.length;
    final avg = List<double>.filled(size, 0.0);

    for (final emb in embeddings) {
      for (int i = 0; i < size; i++) {
        avg[i] += emb[i];
      }
    }
    for (int i = 0; i < size; i++) {
      avg[i] /= embeddings.length;
    }

    debugPrint('[Embedding] averageEmbeddings() — averaged ${embeddings.length} embeddings, re-normalizing...');
    return _l2Normalize(avg);
  }

  // ── Cosine Similarity ─────────────────────────────────────────────────────

  double cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length) return 0.0;
    double dot = 0.0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
    }
    return dot.clamp(-1.0, 1.0);
  }

  // ── Check if two embeddings match ─────────────────────────────────────────

  bool isMatch(List<double> embedding1, List<double> embedding2) {
    final similarity = cosineSimilarity(embedding1, embedding2);
    final threshold = _resolvedMatchThreshold();
    debugPrint('[Embedding] cosineSimilarity=${similarity.toStringAsFixed(4)}, threshold=$threshold, match=${similarity >= threshold}');
    return similarity >= threshold;
  }

  double _resolvedMatchThreshold() {
    final parsed = double.tryParse(faceMatchThresholdRaw);
    if (parsed == null) return _defaultMatchThreshold;
    return parsed.clamp(0.55, 0.85);
  }

  // ── Save embedding to SharedPreferences ───────────────────────────────────

  Future<void> saveEmbedding(String studentId, List<double> embedding) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_embeddingKey$studentId',
      jsonEncode(embedding),
    );
    debugPrint('[Embedding] 💾 saveEmbedding("$studentId") — size=${embedding.length}');
  }

  // ── Load embedding from SharedPreferences ─────────────────────────────────

  Future<List<double>?> loadEmbedding(String studentId) async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString('$_embeddingKey$studentId');

    debugPrint('[Embedding] loadEmbedding("$studentId") — found: ${data != null}');

    if (data == null) return null;

    final list = List<double>.from(jsonDecode(data));
    debugPrint('[Embedding] Loaded embedding size: ${list.length}, [0]=${list[0].toStringAsFixed(4)}');
    return list;
  }

  // ── Check if embedding exists for student ─────────────────────────────────

  Future<bool> hasEmbedding(String studentId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey('$_embeddingKey$studentId');
  }

  // ── Delete embedding (e.g. on logout) ─────────────────────────────────────

  Future<void> deleteEmbedding(String studentId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_embeddingKey$studentId');
  }

  // ── Cleanup ───────────────────────────────────────────────────────────────

  void dispose() {
    _interpreter?.close();
    _faceDetector.close();
    _isInitialized = false;
  }
}
