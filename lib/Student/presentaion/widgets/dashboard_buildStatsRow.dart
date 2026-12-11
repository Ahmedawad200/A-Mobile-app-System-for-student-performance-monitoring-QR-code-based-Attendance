import 'package:flutter/material.dart';
import '../../../shared/utils/app_colors.dart';

/// Stats row: 3-column grid (Courses, Avg score, Credits).
/// All values come from real API data — no static/hardcoded content.
class DashboardStatsRow extends StatelessWidget {
  final int coursesCount;
  final double? averageCurrent;
  final double? averagePredicted;

  /// Total credit hours summed from the student's current courses.
  /// Computed in DashboardPage from courses list.
  final int creditHours;

  const DashboardStatsRow({
    super.key,
    required this.coursesCount,
    this.averageCurrent,
    this.averagePredicted,
    this.creditHours = 0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── 3-column stat grid
        Row(
          children: [
            Expanded(
              child: _GridStatCard(
                icon: Icons.menu_book_rounded,
                iconBgColor:
                    isDark ? const Color(0xFF0C2A50) : const Color(0xFFE6F1FB),
                iconColor: AppColors.primaryBlue,
                value: '$coursesCount',
                label: 'Courses',
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GridStatCard(
                icon: Icons.trending_up_rounded,
                iconBgColor:
                    isDark ? const Color(0xFF4A2A05) : const Color(0xFFFFEDD5),
                iconColor: AppColors.offlineOrange,
                value: averageCurrent != null
                    ? '${averageCurrent!.toStringAsFixed(1)}%'
                    : '—',
                label: 'Avg score',
                valueColor: averageCurrent != null
                    ? (isDark
                        ? const Color(0xFFF9B16A)
                        : AppColors.offlineOrange)
                    : null,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GridStatCard(
                icon: Icons.access_time_rounded,
                iconBgColor:
                    isDark ? const Color(0xFF0C3A21) : const Color(0xFFDCFCE7),
                iconColor: AppColors.accentGreen,
                value: creditHours > 0 ? '$creditHours' : '—',
                label: 'Credits',
                valueColor: isDark
                    ? const Color(0xFF86EFAC)
                    : const Color(0xFF15803D),
                isDark: isDark,
              ),
            ),
          ],
        ),

        // ── Predicted avg strip (only shown when AI prediction exists)
        if (averagePredicted != null) ...[
          const SizedBox(height: 10),
          _PredictedAvgCard(
            averagePredicted: averagePredicted!,
            averageCurrent: averageCurrent,
            isDark: isDark,
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// 3-column stat card
// ─────────────────────────────────────────────────────────────
class _GridStatCard extends StatelessWidget {
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final String value;
  final String label;
  final Color? valueColor;
  final bool isDark;

  const _GridStatCard({
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.value,
    required this.label,
    this.valueColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = valueColor ??
        (isDark ? AppColors.textPrimaryDark : AppColors.tertiaryBlack);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlue
              : AppColors.primaryBlue.withOpacity(0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.35)
                : AppColors.primaryBlue.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: textColor,
                letterSpacing: -0.3,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? AppColors.textMutedDark : AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Predicted avg strip — visible only when AI prediction exists
// ─────────────────────────────────────────────────────────────
class _PredictedAvgCard extends StatelessWidget {
  final double averagePredicted;
  final double? averageCurrent;
  final bool isDark;

  const _PredictedAvgCard({
    required this.averagePredicted,
    this.averageCurrent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final delta =
        averageCurrent != null ? averagePredicted - averageCurrent! : null;
    final isUp = delta == null || delta >= 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlue
              : AppColors.primaryBlue.withOpacity(0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.30)
                : AppColors.primaryBlue.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.primaryBlue.withOpacity(0.18)
                  : const Color(0xFFE6F1FB),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: AppColors.primaryBlue,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Predicted avg',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${averagePredicted.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.tertiaryBlack,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
          if (delta != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isUp
                    ? (isDark
                        ? const Color(0xFF0D2D1A)
                        : const Color(0xFFEAF3DE))
                    : (isDark
                        ? const Color(0xFF3A1005)
                        : const Color(0xFFFCEBEB)),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isUp
                        ? Icons.arrow_upward_rounded
                        : Icons.arrow_downward_rounded,
                    size: 12,
                    color: isUp
                        ? const Color(0xFF1D9E75)
                        : const Color(0xFFD85A30),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${delta.abs().toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isUp
                          ? const Color(0xFF1D9E75)
                          : const Color(0xFFD85A30),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
