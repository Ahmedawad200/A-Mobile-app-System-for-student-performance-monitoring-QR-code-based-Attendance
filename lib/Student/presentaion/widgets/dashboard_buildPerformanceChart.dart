import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../helpers/course_grade_constants.dart';
import '../../../shared/utils/app_colors.dart';

/// Bar chart showing Current vs Predicted score per course.
class DashboardPerformanceChart extends StatelessWidget {
  final List<Map<String, dynamic>> courses;

  const DashboardPerformanceChart({
    super.key,
    required this.courses,
  });

  /// Current % = earned / courseTotalDegrees (100), same scale as Predicted.
  static double? _computeCurrent(Map<String, dynamic>? evaluation) {
    if (evaluation == null) return null;
    double earned = 0;
    void add(num? value) {
      if (value != null) earned += (value).toDouble();
    }
    add(evaluation['midterm']);
    add(evaluation['yearwork']);
    add(evaluation['attendance']);
    final lab = evaluation['labscore'] as num?;
    if (lab != null && lab.toDouble() > 0) add(lab);
    add(evaluation['finalexam']);
    return (earned / courseTotalDegrees) * 100.0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final data = <_ChartPoint>[];
    for (final course in courses) {
      final offering = course['lecturecourseoffering'] as Map<String, dynamic>?;
      final courseData = offering?['course'] as Map<String, dynamic>?;
      final code = courseData?['coursecode']?.toString() ?? '?';
      final evaluation = course['evaluation'] as Map<String, dynamic>?;
      double? current;
      if (evaluation != null && evaluation['totalgrade'] != null) {
        current = (evaluation['totalgrade'] as num).toDouble();
      } else {
        current = _computeCurrent(evaluation);
      }
      final hasFinal =
          evaluation?['finalexam'] != null || evaluation?['totalgrade'] != null;
      final predicted =
          hasFinal ? null : (course['predicted_course_percentage'] as double?);
      data.add(_ChartPoint(code: code, current: current, predicted: predicted));
    }

    if (data.isEmpty) {
      return _buildEmpty(context, isDark);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlue
              : AppColors.primaryBlue.withOpacity(0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.45)
                : AppColors.primaryBlue.withOpacity(0.06),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, 0),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _legendDot(AppColors.primaryBlue, isDark),
              const SizedBox(width: 6),
              Text('Current',
                  style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? AppColors.textMutedDark
                          : AppColors.textSecondary)),
              const SizedBox(width: 16),
              _legendDot(AppColors.primaryBlue.withOpacity(0.4), isDark),
              const SizedBox(width: 6),
              Text('Predicted',
                  style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? AppColors.textMutedDark
                          : AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: 100,
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final i = group.x.toInt();
                      if (i < 0 || i >= data.length) return null;
                      final point = data[i];
                      final label = rodIndex == 0 ? 'Current' : 'Predicted';
                      final value =
                          rodIndex == 0 ? point.current : point.predicted;
                      return BarTooltipItem(
                        '$label: ${value?.toStringAsFixed(1) ?? "—"}%',
                        TextStyle(
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.tertiaryBlack,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= data.length) return const SizedBox();
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            data[i].code,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.textMutedDark
                                  : AppColors.textSecondary,
                            ),
                          ),
                        );
                      },
                      reservedSize: 28,
                      interval: 1,
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          value.toInt().toString(),
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark
                                ? AppColors.textMutedDark
                                : AppColors.textSecondary,
                          ),
                        );
                      },
                      interval: 25,
                    ),
                  ),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: isDark
                        ? AppColors.textMutedDark.withOpacity(0.12)
                        : Colors.black.withOpacity(0.06),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: data.asMap().entries.map((entry) {
                  final i = entry.key;
                  final p = entry.value;
                  final currentY =
                      (p.current ?? 0).toDouble().clamp(0.0, 100.0);
                  final predictedY =
                      (p.predicted ?? 0).toDouble().clamp(0.0, 100.0);
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: currentY,
                        color: AppColors.primaryBlue,
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4)),
                      ),
                      BarChartRodData(
                        toY: predictedY,
                        color: AppColors.primaryBlue.withOpacity(0.45),
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4)),
                      ),
                    ],
                    barsSpace: 6,
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, bool isDark) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  Widget _buildEmpty(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isDark
                ? AppColors.borderDarkBlue
                : AppColors.primaryBlue.withOpacity(0.08)),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: AppColors.primaryBlue.withOpacity(0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 0),
                ),
              ]
            : null,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bar_chart_rounded,
                size: 40,
                color: isDark
                    ? AppColors.textMutedDark
                    : AppColors.tertiaryLightGray),
            const SizedBox(height: 12),
            Text(
              'No data for chart',
              style: TextStyle(
                fontSize: 13,
                color: isDark
                    ? AppColors.textMutedDark
                    : AppColors.tertiaryLightGray,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartPoint {
  final String code;
  final double? current;
  final double? predicted;

  _ChartPoint({required this.code, this.current, this.predicted});
}
