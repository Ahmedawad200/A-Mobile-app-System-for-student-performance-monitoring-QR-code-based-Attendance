import 'dart:convert';
import '../prediction/prediction.dart';
import '../services/secure_storage_service.dart';

/// Configuration class for Mode 3 custom prediction weights
class Mode3Config {
  final double intercept;
  final double maxFinal;
  final Map<String, double> weights;

  const Mode3Config({
    required this.intercept,
    required this.maxFinal,
    required this.weights,
  });

  /// Convert to PredictionModeConfig for use with PredictionService
  PredictionModeConfig toPredictionModeConfig() {
    return PredictionModeConfig(
      mode: PredictionMode.mode3Custom,
      attendanceWeight: weights['attendance'] ?? 0.0,
      assignmentsWeight: weights['assignments'] ?? 0.0,
      quizzesWeight: weights['quizzes'] ?? 0.0,
      practicalWeight: weights['practical'] ?? 0.0,
      midtermWeight: weights['midterm'] ?? 0.0,
      finalMax: maxFinal,
    );
  }

  Map<String, dynamic> toJson() => {
        'intercept': intercept,
        'maxFinal': maxFinal,
        'weights': weights,
      };

  factory Mode3Config.fromJson(Map<String, dynamic> json) {
    return Mode3Config(
      intercept: (json['intercept'] as num).toDouble(),
      maxFinal: (json['maxFinal'] as num).toDouble(),
      weights: Map<String, double>.from(
        (json['weights'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, (value as num).toDouble()),
        ),
      ),
    );
  }

  Mode3Config copyWith({
    double? intercept,
    double? maxFinal,
    Map<String, double>? weights,
  }) {
    return Mode3Config(
      intercept: intercept ?? this.intercept,
      maxFinal: maxFinal ?? this.maxFinal,
      weights: weights ?? Map<String, double>.from(this.weights),
    );
  }
}

/// Manager class for saving and loading grade prediction settings
class GradeSettingsManager {
  static const String _modeKey = 'prediction_mode';
  static const String _configKey = 'mode3_config';

  // Save Prediction Mode (1, 2, or 3)
  static Future<void> setMode(PredictionMode mode) async {
    final int modeInt = _modeToInt(mode);
    await SecureStorageService.setInt(_modeKey, modeInt);
  }

  static Future<PredictionMode> getMode() async {
    final int modeInt = (await SecureStorageService.getInt(_modeKey)) ?? 1;
    return _intToMode(modeInt);
  }

  // Save Mode 3 Configuration
  static Future<void> setMode3Config(Mode3Config config) async {
    final String encoded = jsonEncode(config.toJson());
    await SecureStorageService.setString(_configKey, encoded);
  }

  static Future<Mode3Config> getMode3Config() async {
    final String? encoded = await SecureStorageService.getString(_configKey);

    if (encoded == null) {
      // Default: standard weights — midterm 40%, assignments+quizzes 20%,
      // lecture attendance 30%, section attendance 10%.
      return const Mode3Config(
        intercept: 0.0,
        maxFinal: 60.0,
        weights: {
          // Combined attendance (lecture 30% + section 10%) = 40%.
          'attendance': 40.0,
          'assignments': 10.0,
          'quizzes': 10.0,
          // No lab in this standard scheme.
          'practical': 0.0,
          'midterm': 40.0,
        },
      );
    }

    final Map<String, dynamic> decoded = jsonDecode(encoded);
    return Mode3Config.fromJson(decoded);
  }

  // Helper methods
  static int _modeToInt(PredictionMode mode) {
    switch (mode) {
      case PredictionMode.mode1WithPractical:
        return 1;
      case PredictionMode.mode2WithoutPractical:
        return 2;
      case PredictionMode.mode3Custom:
        return 3;
    }
  }

  static PredictionMode _intToMode(int modeInt) {
    switch (modeInt) {
      case 1:
        return PredictionMode.mode1WithPractical;
      case 2:
        return PredictionMode.mode2WithoutPractical;
      case 3:
        return PredictionMode.mode3Custom;
      default:
        return PredictionMode.mode1WithPractical;
    }
  }
}
