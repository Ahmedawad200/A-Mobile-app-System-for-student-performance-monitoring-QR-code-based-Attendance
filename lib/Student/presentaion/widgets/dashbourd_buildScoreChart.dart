import 'package:flutter/material.dart';
import '../../../helpers/course_grade_constants.dart';
import '../../../helpers/grade_letter_scale.dart';
import '../../../shared/utils/app_colors.dart';

class ScoreChart extends StatelessWidget {
  final List<Map<String, dynamic>> courses;

  /// Optional: when provided, tapping a course card will call this with the course map.
  final void Function(Map<String, dynamic> course)? onCourseTap;

  const ScoreChart({
    super.key,
    required this.courses,
    this.onCourseTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (courses.isEmpty) {
      return _buildEmptyState(context, isDark);
    }

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : AppColors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        border: isDark
            ? Border.all(color: AppColors.borderDarkBlue, width: 1)
            : Border.all(
                color: AppColors.primaryBlue.withOpacity(0.08), width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.5)
                : AppColors.primaryBlue.withOpacity(0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.08),
              blurRadius: 22,
              offset: const Offset(0, 0),
            ),
          if (!isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLegend(context, isDark),
          const SizedBox(height: 18),
          ...courses.asMap().entries.map((entry) {
                final index = entry.key;
                final course = entry.value;
                final courseCode = (course['lecturecourseoffering'] as Map<String, dynamic>?)?['course']?['coursecode']?.toString() ?? 'course_$index';
                return _ScoreChartCard(
                  key: ValueKey(courseCode),
                  course: course,
                  isDark: isDark,
                  onTap: onCourseTap != null ? () => onCourseTap!(course) : null,
                  computeCurrent: _computeCurrentGradeFromEvaluation,
                  getColorForScore: _getColorForScore,
                  getGradientForScore: _getGradientForScore,
                );
              }),
          const SizedBox(height: 12),
          _buildInfoNote(context, isDark),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: isDark
            ? Border.all(color: AppColors.borderDarkBlue, width: 1)
            : null,
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.4)
                : Colors.black.withOpacity(0.06),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.06),
              blurRadius: 16,
              offset: const Offset(0, 0),
            ),
        ],
      ),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.bar_chart_rounded,
              size: 48,
              color: isDark
                  ? AppColors.textMutedDark
                  : AppColors.tertiaryLightGray,
            ),
            const SizedBox(height: 12),
            Text(
              'No courses with grades yet',
              style: TextStyle(
                color: isDark
                    ? AppColors.textMutedDark
                    : AppColors.tertiaryLightGray,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Grades and predictions will appear here',
              style: TextStyle(
                color: isDark
                    ? AppColors.textMutedDark.withOpacity(0.8)
                    : AppColors.tertiaryLightGray.withOpacity(0.9),
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegend(BuildContext context, bool isDark) {
    final muted = isDark ? AppColors.textMutedDark : AppColors.textSecondary;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.4),
                  blurRadius: 4,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text('Current', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: muted)),
          const SizedBox(width: 14),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.25),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.5),
                width: 1,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text('Predicted Total', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: muted), maxLines: 1),
        ],
      ),
    );
  }

  Widget _buildInfoNote(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.primaryBlue.withOpacity(0.08)
            : AppColors.primaryBlue.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: isDark
            ? Border.all(color: AppColors.borderDarkBlue, width: 1)
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.primaryBlue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Current = midterm, year work & attendance. Predicted Total includes expected final exam. Tap a course for full breakdown.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color:
                    isDark ? AppColors.textMutedDark : AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getColorForScore(int score) {
    if (score >= 85) return AppColors.successScore;
    if (score >= 70) return AppColors.primary;
    if (score >= 60) return AppColors.predicted;
    return AppColors.primary; // Current (midterm + yearwork + attendance): use app blue, not red
  }

  LinearGradient _getGradientForScore(int score) {
    if (score >= 85) {
      return const LinearGradient(
        colors: [
          Color(0xFF34D399),
          Color(0xFF6EE7B7),
        ],
      );
    }
    if (score >= 70) return AppColors.progressGradient;
    if (score >= 60) return AppColors.predictedBadgeGradient;
    return AppColors.progressGradient; // Current: use app blue, not red
  }

  /// Current % = earned / courseTotalDegrees (100). Same scale as Predicted (40+60 or 50+50).
  double? _computeCurrentGradeFromEvaluation(Map<String, dynamic>? evaluation) {
    if (evaluation == null) return null;
    double earned = 0;
    void add(num? value) {
      if (value != null) earned += value.toDouble();
    }
    add(evaluation['midterm'] as num?);
    add(evaluation['yearwork'] as num?);
    add(evaluation['attendance'] as num?);
    final lab = evaluation['labscore'] as num?;
    if (lab != null && lab.toDouble() > 0) add(lab);
    add(evaluation['finalexam'] as num?);
    return (earned / courseTotalDegrees) * 100.0;
  }
}

class _ScoreChartCard extends StatelessWidget {
  final Map<String, dynamic> course;
  final bool isDark;
  final VoidCallback? onTap;
  final double? Function(Map<String, dynamic>?) computeCurrent;
  final Color Function(int) getColorForScore;
  final LinearGradient Function(int) getGradientForScore;

  const _ScoreChartCard({
    super.key,
    required this.course,
    required this.isDark,
    this.onTap,
    required this.computeCurrent,
    required this.getColorForScore,
    required this.getGradientForScore,
  });

  @override
  Widget build(BuildContext context) {
    final lectureCourseOffering =
        course['lecturecourseoffering'] as Map<String, dynamic>?;
    final courseData =
        lectureCourseOffering?['course'] as Map<String, dynamic>?;
    final courseName = courseData?['coursename']?.toString() ?? 'Unknown';
    final courseCode = courseData?['coursecode']?.toString() ?? 'N/A';
    final hasLabValue = courseData?['haslab']?.toString().toUpperCase();
    final hasLab = hasLabValue == 'YES';
    final evaluation = course['evaluation'] as Map<String, dynamic>?;
    final rawPredicted = course['predicted_course_percentage'] as double?;

    final bool hasFinalOrTotal =
        evaluation?['finalexam'] != null || evaluation?['totalgrade'] != null;
    final double? predictedCourse = hasFinalOrTotal ? null : rawPredicted;

    double? currentScore;
    String scoreDisplay;
    String scoreInfo;

    if (evaluation != null) {
      final totalGrade = evaluation['totalgrade'];
      if (totalGrade != null) {
        currentScore = (totalGrade as num).toDouble();
        scoreDisplay = '${currentScore.toStringAsFixed(1)}%';
        scoreInfo = ''; // Current: show percentage only, no letter grade
      } else {
        final computed = computeCurrent(evaluation);
        if (computed != null) {
          currentScore = computed;
          scoreDisplay = '${currentScore.toStringAsFixed(1)}%';
          scoreInfo = ''; // Current: show percentage only, no letter grade
        } else {
          scoreDisplay = 'N/A';
          scoreInfo = 'No grades yet';
        }
      }
    } else {
      scoreDisplay = 'N/A';
      scoreInfo = 'No grades yet';
    }

    final scoreColor = currentScore != null
        ? getColorForScore(currentScore.toInt())
        : AppColors.textMutedDark;
    // Current = midterm + yearwork + attendance; use app blue (not red) for progress.
    final progressGradient = AppColors.progressGradient;

    final cardContent = Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlue
              : AppColors.primaryBlue.withOpacity(0.06),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (currentScore != null ? scoreColor : AppColors.primaryBlue)
                .withOpacity(isDark ? 0.15 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 0),
            ),
          if (!isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.primaryBlue.withOpacity(0.18)
                                      : AppColors.primary.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: isDark
                                      ? Border.all(
                                          color: AppColors.primaryBlue
                                              .withOpacity(0.3),
                                          width: 1,
                                        )
                                      : null,
                                ),
                                child: Text(
                                  courseCode,
                                  style: TextStyle(
                                    color: isDark
                                        ? AppColors.textCodeDark
                                        : AppColors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: hasLab
                                      ? null
                                      : (isDark
                                          ? AppColors.textMutedDark
                                              .withOpacity(0.2)
                                          : AppColors.textSecondary
                                              .withOpacity(0.12)),
                                  gradient: hasLab
                                      ? AppColors.predictedBadgeGradient
                                      : null,
                                  borderRadius: BorderRadius.circular(8),
                                  border: hasLab
                                      ? null
                                      : Border.all(
                                          color: isDark
                                              ? AppColors.textMutedDark
                                                  .withOpacity(0.3)
                                              : AppColors.textSecondary
                                                  .withOpacity(0.25),
                                          width: 1,
                                        ),
                                  boxShadow: hasLab
                                      ? [
                                          BoxShadow(
                                            color: AppColors.primaryBlue
                                                .withOpacity(0.25),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  hasLab ? 'Lab' : 'No Lab',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: hasLab
                                        ? Colors.white
                                        : (isDark
                                            ? AppColors.textMutedDark
                                            : AppColors.textSecondary),
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            courseName,
                            style: TextStyle(
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.tertiaryBlack,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      fit: FlexFit.loose,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: predictedCourse != null
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 70,
                                  child: Text(
                                    'Current',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppColors.textMutedDark
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _CurrentScoreBadge(
                                  score: currentScore,
                                  scoreDisplay: scoreDisplay,
                                  scoreInfo: scoreInfo,
                                  scoreColor: scoreColor,
                                  getGradientForScore: getGradientForScore,
                                ),
                              ],
                            ),
                            if (predictedCourse != null) ...[
                              const SizedBox(width: 10),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 72,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Predicted Total',
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? AppColors.textMutedDark
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _PredictedBadge(
                                    score: predictedCourse,
                                    letter: totalToLetter(predictedCourse),
                                    isDark: isDark,
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _ProgressBar(
                  currentScore: currentScore,
                  predictedScore: predictedCourse,
                  scoreColor: scoreColor,
                  progressGradient: progressGradient,
                  isDark: isDark,
                ),
                const SizedBox(height: 6),
                Text(
                  predictedCourse != null
                      ? 'On track for ~${predictedCourse.toStringAsFixed(1)}% final'
                      : currentScore != null
                          ? 'Waiting for prediction'
                          : 'No grades yet',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return cardContent;
  }
}

class _CurrentScoreBadge extends StatelessWidget {
  final double? score;
  final String scoreDisplay;
  final String scoreInfo;
  final Color scoreColor;
  final LinearGradient Function(int) getGradientForScore;

  const _CurrentScoreBadge({
    required this.score,
    required this.scoreDisplay,
    required this.scoreInfo,
    required this.scoreColor,
    required this.getGradientForScore,
  });

  @override
  Widget build(BuildContext context) {
    final hasNoScore = score == null;
    return Container(
      width: 70,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        gradient: hasNoScore
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF2563EB),
                  Color(0xFF1D4ED8),
                ],
              ),
        color: hasNoScore ? Colors.grey.withOpacity(0.2) : null,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasNoScore
              ? Colors.grey.withOpacity(0.4)
              : Colors.white.withOpacity(0.2),
          width: 1,
        ),
        boxShadow: hasNoScore
            ? null
            : [
                BoxShadow(
                  color: AppColors.primaryBlueDark.withOpacity(0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            scoreDisplay,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: hasNoScore ? Colors.grey : Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (scoreInfo.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              scoreInfo,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: hasNoScore ? Colors.grey : Colors.white.withOpacity(0.9),
                fontSize: 8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PredictedBadge extends StatelessWidget {
  final double score;
  final String letter;
  final bool isDark;

  const _PredictedBadge({
    required this.score,
    required this.letter,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark
        ? AppColors.primaryBlue.withOpacity(0.18)
        : AppColors.primaryBlue.withOpacity(0.08);
    final borderColor = isDark
        ? AppColors.primaryBlue.withOpacity(0.4)
        : AppColors.primaryBlue.withOpacity(0.25);
    final textColor = isDark ? AppColors.textCodeDark : const Color(0xFF1D4ED8);
    final labelColor = isDark
        ? AppColors.textMutedDark
        : AppColors.primaryBlueDark.withOpacity(0.85);

    return Container(
      width: 72,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(isDark ? 0.1 : 0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 60,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.trending_up_rounded,
                  color: textColor,
                  size: 12,
                ),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(
                    '${score.toStringAsFixed(1)}%',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            letter,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: labelColor,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final double? currentScore;
  final double? predictedScore;
  final Color scoreColor;
  final LinearGradient progressGradient;
  final bool isDark;

  const _ProgressBar({
    required this.currentScore,
    required this.predictedScore,
    required this.scoreColor,
    required this.progressGradient,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final trackColor = isDark
        ? AppColors.primaryBlue.withOpacity(0.12)
        : Colors.black.withOpacity(0.06);
    final predictedFactor = ((predictedScore ?? 0) / 100).clamp(0.0, 1.0);
    final currentFactor = ((currentScore ?? 0) / 100).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullWidth = constraints.maxWidth;
        return ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 8,
            width: fullWidth,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 8,
                  width: fullWidth,
                  decoration: BoxDecoration(
                    color: trackColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                if (predictedScore != null && predictedScore! > 0)
                  Positioned(
                    left: 0,
                    child: Container(
                      height: 8,
                      width: fullWidth * predictedFactor,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            AppColors.primaryBlue.withOpacity(0.28),
                            AppColors.predicted.withOpacity(0.38),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                if (currentScore != null && currentScore! > 0)
                  Positioned(
                    left: 0,
                    child: Container(
                      height: 8,
                      width: fullWidth * currentFactor,
                      decoration: BoxDecoration(
                        gradient: progressGradient,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: scoreColor.withOpacity(0.35),
                            blurRadius: 3,
                            offset: const Offset(0, 0),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
