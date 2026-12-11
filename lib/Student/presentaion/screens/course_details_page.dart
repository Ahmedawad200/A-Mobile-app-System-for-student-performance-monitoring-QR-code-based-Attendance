import 'package:flutter/material.dart';
import '../../domain/entities/CourseSearchgEntity.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/widgets/hover_scale_widget.dart';

class CourseDetailsPage extends StatelessWidget {
  final CourseEntitySearch course;

  const CourseDetailsPage({super.key, required this.course});

  static const LinearGradient _blueGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.primaryBlue, AppColors.secondaryBlue],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: _blueGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.menu_book_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                course.courseCode,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: AnimatedGradientBackground(
        colors: AppColors.animatedGradientColors,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: 0.9 + (0.1 * value),
                      child: Opacity(
                        opacity: value,
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.bgCard : colorScheme.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isDark
                                  ? AppColors.primaryBlue.withOpacity(0.35)
                                  : AppColors.secondaryBlue.withOpacity(0.22),
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: isDark
                                    ? Colors.black.withOpacity(0.4)
                                    : AppColors.primaryBlue.withOpacity(0.2),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      gradient: _blueGradient,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primaryBlue
                                              .withOpacity(0.3),
                                          blurRadius: 12,
                                          spreadRadius: 2,
                                        ),
                                      ],
                                    ),
                                    child: CircleAvatar(
                                      radius: 32,
                                      backgroundColor: Colors.white,
                                      child: Text(
                                        course.courseCode.isNotEmpty
                                            ? course.courseCode[0].toUpperCase()
                                            : "?",
                                        style: const TextStyle(
                                          color: AppColors.primaryBlue,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 20),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          course.courseCode,
                                          style: theme.textTheme.titleLarge
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryBlue,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          course.courseName,
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: colorScheme.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 4,
                      height: 22,
                      decoration: BoxDecoration(
                        gradient: _blueGradient,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: _blueGradient,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.secondaryBlue.withOpacity(
                              isDark ? 0.4 : 0.25,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.info_outline_rounded, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      "Course Information",
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.tertiaryBlack,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildInfoCard(
                  context: context,
                  icon: Icons.calendar_today_rounded,
                  label: "Academic Year",
                  value: course.academicYear > 0 ? course.academicYear.toString() : '—',
                  color: AppColors.secondaryBlue,
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildInfoCard(
                  context: context,
                  icon: Icons.school_rounded,
                  label: "Semester",
                  value: course.semester,
                  color: AppColors.primaryBlue,
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildInfoCard(
                  context: context,
                  icon: Icons.menu_book_rounded,
                  label: "Credit Hours",
                  value: course.creditHours > 0 ? '${course.creditHours} Credits' : '—',
                  color: AppColors.secondaryBlue,
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildInfoCard(
                  context: context,
                  icon: Icons.science_rounded,
                  label: "Laboratory",
                  value: course.hasLab ? "Yes" : "No",
                  color: course.hasLab ? AppColors.successScore : AppColors.tertiaryGray,
                  isDark: isDark,
                ),
                if (course.letterGrade != null ||
                    course.totalGrade != null) ...[
                  const SizedBox(height: 24),
                  Text(
                    "Grade Information",
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (course.letterGrade != null)
                  _buildInfoCard(
                    context: context,
                    icon: Icons.grade_rounded,
                    label: "Letter Grade",
                    value: course.letterGrade!,
                    color: AppColors.successScore,
                    highlight: true,
                    isDark: isDark,
                  ),
                if (course.letterGrade != null && course.totalGrade != null)
                  const SizedBox(height: 12),
                if (course.totalGrade != null)
                  _buildInfoCard(
                    context: context,
                    icon: Icons.assessment_rounded,
                    label: "Total Grade",
                    value: course.totalGrade!.toStringAsFixed(2),
                    color: AppColors.primaryBlue,
                    highlight: true,
                    isDark: isDark,
                  ),
                const SizedBox(height: 32),
                HoverScaleWidget(
                  onTap: () {
                    // TODO: Navigate to course materials
                  },
                  child: Container(
                    width: double.infinity,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: _blueGradient,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryBlue.withOpacity(0.35),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(
                        Icons.description_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      label: Text(
                        "View Related Materials",
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () {
                        // TODO: Navigate to course materials
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    bool highlight = false,
    bool isDark = false,
  }) {
    final theme = Theme.of(context);
    final cardBg = isDark ? AppColors.bgSurfaceElevated : Colors.white;
    final labelColor = isDark ? AppColors.textMutedDark : AppColors.textSecondary;
    final valueColor = highlight
        ? color
        : (isDark ? AppColors.textPrimaryDark : AppColors.tertiaryBlack);
    final borderColor = isDark ? AppColors.borderDarkBlue : color.withOpacity(0.2);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, animValue, child) {
        return Transform.translate(
          offset: Offset(-20 * (1 - animValue), 0),
          child: Opacity(
            opacity: animValue,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withOpacity(0.3)
                        : color.withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withOpacity(isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: color.withOpacity(isDark ? 0.35 : 0.25),
                        width: 1,
                      ),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: labelColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          value,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                            color: valueColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
