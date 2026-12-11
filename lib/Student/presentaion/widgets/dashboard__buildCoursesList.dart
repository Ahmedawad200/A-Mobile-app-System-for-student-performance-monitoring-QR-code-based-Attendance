import 'package:flutter/material.dart';
import 'package:qra/Student/presentaion/screens/dashboard_page.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/page_transitions.dart';

// Responsive helper for CoursesList
class CoursesListResponsive {
  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 600;

  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= 600 &&
      MediaQuery.of(context).size.width < 1200;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= 1200;

  static double getCardPadding(BuildContext context) {
    if (isDesktop(context)) return 20;
    if (isTablet(context)) return 18;
    return 16;
  }

  static double getIconSize(BuildContext context) {
    if (isDesktop(context)) return 28;
    if (isTablet(context)) return 26;
    return 24;
  }

  static double getIconPadding(BuildContext context) {
    if (isDesktop(context)) return 14;
    if (isTablet(context)) return 13;
    return 12;
  }

  static double getTitleFontSize(BuildContext context) {
    if (isDesktop(context)) return 18;
    if (isTablet(context)) return 17;
    return 16;
  }

  static double getCodeFontSize(BuildContext context) {
    if (isDesktop(context)) return 13;
    if (isTablet(context)) return 12.5;
    return 12;
  }

  static double getInfoFontSize(BuildContext context) {
    if (isDesktop(context)) return 13;
    if (isTablet(context)) return 12.5;
    return 12;
  }

  static double getInfoIconSize(BuildContext context) {
    if (isDesktop(context)) return 15;
    if (isTablet(context)) return 14.5;
    return 14;
  }

  static double getSpacingBetweenInfo(BuildContext context) {
    if (isMobile(context)) return 8;
    return 12;
  }

  static double getCardMargin(BuildContext context) {
    if (isDesktop(context)) return 18;
    if (isTablet(context)) return 17;
    return 16;
  }
}

class CoursesList extends StatelessWidget {
  final List<Map<String, dynamic>> courses;

  const CoursesList({
    super.key,
    required this.courses,
  });

  @override
  Widget build(BuildContext context) {
    if (courses.isEmpty) {
      return _buildEmptyState(context);
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      cacheExtent: 120,
      itemCount: courses.length,
      itemBuilder: (context, index) {
        final course = courses[index];
        final lectureCourseOffering =
            course['lecturecourseoffering'] as Map<String, dynamic>?;
        final courseData =
            lectureCourseOffering?['course'] as Map<String, dynamic>?;

        final courseName =
            courseData?['coursename']?.toString() ?? 'Unknown Course';
        final courseCode = courseData?['coursecode']?.toString() ?? 'N/A';
        final credits = courseData?['credithours'] as int? ?? 0;
        final semester =
            lectureCourseOffering?['semester']?.toString() ?? 'N/A';
        final year =
            lectureCourseOffering?['academicyear']?.toString() ?? 'N/A';
        final hasLabValue = courseData?['haslab']?.toString().toUpperCase();
        final hasLab = hasLabValue == 'YES';

        return _CourseCard(
          key: ValueKey('$courseCode-$semester-$year'),
          course: course,
          courseCode: courseCode,
          courseName: courseName,
          credits: credits,
          semester: semester,
          year: year,
          hasLab: hasLab,
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = CoursesListResponsive.isMobile(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: isDark
            ? Border.all(color: AppColors.borderDark, width: 1)
            : Border.all(
                color: AppColors.primaryBlue.withOpacity(0.06), width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.35)
                : AppColors.primaryBlue.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.primaryBlue.withOpacity(0.15)
                    : AppColors.primaryBlue.withOpacity(0.08),
                shape: BoxShape.circle,
                border: isDark
                    ? Border.all(color: AppColors.borderDarkBlue, width: 1)
                    : null,
              ),
              child: Icon(
                Icons.menu_book_rounded,
                size: isMobile ? 48 : 56,
                color: isDark
                    ? AppColors.textCodeDark
                    : AppColors.primaryBlue.withOpacity(0.7),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No courses found',
              style: TextStyle(
                fontSize: isMobile ? 16 : 18,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.tertiaryBlack,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your enrolled courses will appear here',
              style: TextStyle(
                fontSize: 13,
                color:
                    isDark ? AppColors.textMutedDark : AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  final Map<String, dynamic> course;
  final String courseCode;
  final String courseName;
  final int credits;
  final String semester;
  final String year;
  final bool hasLab;

  const _CourseCard({
    super.key,
    required this.course,
    required this.courseCode,
    required this.courseName,
    required this.credits,
    required this.semester,
    required this.year,
    required this.hasLab,
  });

  bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  Color _titleColor(BuildContext context) =>
      _isDark(context) ? AppColors.textPrimaryDark : AppColors.tertiaryBlack;

  Color _subtitleColor(BuildContext context) =>
      _isDark(context) ? AppColors.textMutedDark : AppColors.textSecondary;

  @override
  Widget build(BuildContext context) {
    final isMobile = CoursesListResponsive.isMobile(context);
    final isDark = _isDark(context);

    return Container(
      margin: EdgeInsets.only(
        bottom: CoursesListResponsive.getCardMargin(context),
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(isMobile ? 18 : 20),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlue
              : AppColors.primaryBlue.withOpacity(0.06),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.3)
                : AppColors.primaryBlue.withOpacity(0.06),
            blurRadius: isMobile ? 18 : 22,
            offset: const Offset(0, 4),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.06),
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
          onTap: () {
            Navigator.push(
              context,
              AdvancedSlidePageRoute(
                page: CourseDetailsPageDashboard(course: course),
                direction: SlideDirection.right,
              ),
            );
          },
          borderRadius: BorderRadius.circular(isMobile ? 18 : 20),
          child: Padding(
            padding: EdgeInsets.all(
              CoursesListResponsive.getCardPadding(context),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final useCompactLayout = constraints.maxWidth < 350;
                return useCompactLayout
                    ? _buildCompactLayout(context)
                    : _buildStandardLayout(context);
              },
            ),
          ),
        ),
      ),
    );
  }

  // Standard layout for normal screen sizes
  Widget _buildStandardLayout(BuildContext context) {
    final isMobile = CoursesListResponsive.isMobile(context);

    return Row(
      children: [
        // Course Icon with gradient and shadow
        Container(
          padding: EdgeInsets.all(
            CoursesListResponsive.getIconPadding(context),
          ),
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue.withOpacity(0.35),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(
            Icons.book_rounded,
            color: Colors.white,
            size: CoursesListResponsive.getIconSize(context),
          ),
        ),
        SizedBox(width: isMobile ? 14 : 18),

        // Course Info
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Course Code pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(0.2),
                    width: 1,
                  ),
                ),
                child: Text(
                  courseCode,
                  style: TextStyle(
                    fontSize: CoursesListResponsive.getCodeFontSize(context),
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 8),

              // Course Name
              Text(
                courseName,
                style: TextStyle(
                  fontSize: CoursesListResponsive.getTitleFontSize(context),
                  fontWeight: FontWeight.w700,
                  color: _titleColor(context),
                  height: 1.25,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),

              // Semester & Credits Info
              Row(
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: CoursesListResponsive.getInfoIconSize(context),
                          color: AppColors.primaryBlue.withOpacity(0.75),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$semester $year',
                            style: TextStyle(
                              fontSize: CoursesListResponsive.getInfoFontSize(
                                  context),
                              fontWeight: FontWeight.w500,
                              color: _subtitleColor(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                      width:
                          CoursesListResponsive.getSpacingBetweenInfo(context)),
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.school_rounded,
                          size: CoursesListResponsive.getInfoIconSize(context),
                          color: AppColors.primaryBlue.withOpacity(0.75),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$credits Credits',
                            style: TextStyle(
                              fontSize: CoursesListResponsive.getInfoFontSize(
                                  context),
                              fontWeight: FontWeight.w500,
                              color: _subtitleColor(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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

        SizedBox(width: isMobile ? 10 : 12),

        // Lab Badge & Arrow
        Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (hasLab)
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 8 : 10,
                  vertical: isMobile ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  gradient: AppColors.predictedBadgeGradient,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Text(
                  'Lab',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            SizedBox(height: hasLab ? 10 : 0),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                color: AppColors.primaryBlue,
                size: isMobile ? 20 : 22,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // Compact layout for very small screens
  Widget _buildCompactLayout(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryBlue.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.book_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      courseCode,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                        letterSpacing: 0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    courseName,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _titleColor(context),
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Column(
              children: [
                if (hasLab)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: AppColors.predictedBadgeGradient,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryBlue.withOpacity(0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Text(
                      'Lab',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primaryBlue,
                    size: 18,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 13,
                  color: AppColors.primaryBlue.withOpacity(0.75),
                ),
                const SizedBox(width: 4),
                Text(
                  '$semester $year',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _subtitleColor(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.school_rounded,
                  size: 13,
                  color: AppColors.primaryBlue.withOpacity(0.75),
                ),
                const SizedBox(width: 4),
                Text(
                  '$credits Credits',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _subtitleColor(context),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
