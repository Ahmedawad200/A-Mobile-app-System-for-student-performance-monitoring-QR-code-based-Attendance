import 'package:flutter/material.dart';
import '../../../../shared/utils/app_colors.dart';
import '../../../models/student_entity.dart';

class StudentCard extends StatelessWidget {
  final StudentEntity student;
  final VoidCallback? onTap; // ← ADDED

  const StudentCard({
    super.key,
    required this.student,
    this.onTap, // ← ADDED
  });

  // ── layout thresholds ──────────────────────────────────────────────────────

  static const double _hideMajorChipWidth = 220;
  static const double _compactGpaWidth = 180;

  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth;

        return Container(
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surface : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue.withOpacity(0.05),
                blurRadius: 15,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              // ✅ Use external onTap if provided, otherwise fallback
              onTap: onTap ?? () => _showStudentDetails(context, cardWidth),
              child: Padding(
                padding: _cardPadding(cardWidth),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _buildAvatar(isDark, cardWidth),
                    SizedBox(width: _avatarSpacing(cardWidth)),
                    Expanded(
                      child: _buildInfo(colorScheme, isDark, cardWidth),
                    ),
                    SizedBox(width: _avatarSpacing(cardWidth)),
                    _buildGpaBadge(isDark, cardWidth),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ── helpers: sizing ────────────────────────────────────────────────────────

  EdgeInsets _cardPadding(double w) {
    if (w < 200) return const EdgeInsets.all(10);
    if (w < 320) return const EdgeInsets.all(12);
    return const EdgeInsets.all(16);
  }

  double _avatarSpacing(double w) => w < 280 ? 10 : 16;

  double _avatarSize(double w) {
    if (w < 200) return 36;
    if (w < 280) return 44;
    return 56;
  }

  double _avatarRadius(double w) {
    if (w < 200) return 10;
    if (w < 280) return 12;
    return 14;
  }

  double _initialsSize(double w) {
    if (w < 200) return 14;
    if (w < 280) return 17;
    return 20;
  }

  // ── avatar ─────────────────────────────────────────────────────────────────

  Widget _buildAvatar(bool isDark, double cardWidth) {
    final size = _avatarSize(cardWidth);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primaryBlue.withOpacity(isDark ? 0.3 : 0.2),
            AppColors.accentPurple.withOpacity(isDark ? 0.25 : 0.15),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(_avatarRadius(cardWidth)),
      ),
      child: Center(
        child: Text(
          _getInitials(student.fullName),
          style: TextStyle(
            color: AppColors.primaryBlue,
            fontSize: _initialsSize(cardWidth),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // ── info section ───────────────────────────────────────────────────────────

  Widget _buildInfo(
      ColorScheme colorScheme,
      bool isDark,
      double cardWidth,
      ) {
    final nameFontSize = cardWidth < 280 ? 14.0 : 16.0;
    final emailFontSize = cardWidth < 280 ? 11.0 : 13.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          student.fullName,
          style: TextStyle(
            fontSize: nameFontSize,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        if (cardWidth >= 200)
          Text(
            student.email,
            style: TextStyle(
              fontSize: emailFontSize,
              color: colorScheme.onSurface.withOpacity(0.6),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        if (cardWidth >= 200) const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _buildInfoChip(
              student.academicLevelString,
              AppColors.primaryBlue,
              isDark,
              cardWidth,
            ),
            if (student.major != null && cardWidth >= _hideMajorChipWidth)
              _buildInfoChip(
                student.major!,
                AppColors.accentPurple,
                isDark,
                cardWidth,
              ),
          ],
        ),
      ],
    );
  }

  // ── chips ──────────────────────────────────────────────────────────────────

  Widget _buildInfoChip(
      String label, Color color, bool isDark, double cardWidth) {
    final hPad = cardWidth < 280 ? 7.0 : 10.0;
    final vPad = cardWidth < 280 ? 3.0 : 4.0;
    final fontSize = cardWidth < 280 ? 10.0 : 11.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ── GPA badge ──────────────────────────────────────────────────────────────

  Widget _buildGpaBadge(bool isDark, double cardWidth) {
    final gpa = student.currentGpa;
    final gpaText = gpa != null ? gpa.toStringAsFixed(2) : 'N/A';
    final gpaColor = _getGpaColor(gpa);
    final compact = cardWidth < _compactGpaWidth;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: gpaColor.withOpacity(isDark ? 0.2 : 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: gpaColor.withOpacity(0.3), width: 1),
      ),
      child: compact
          ? Text(
        gpaText,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: gpaColor,
        ),
      )
          : Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'GPA',
            style: TextStyle(
              fontSize: 10,
              color: gpaColor.withOpacity(0.7),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            gpaText,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: gpaColor,
            ),
          ),
        ],
      ),
    );
  }

  // ── fallback bottom sheet (used when no onTap is provided) ─────────────────

  void _showStudentDetails(BuildContext context, double cardWidth) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 600;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      constraints: isWide
          ? BoxConstraints(maxWidth: screenWidth * 0.55)
          : const BoxConstraints(),
      isScrollControlled: true,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;

        return SafeArea(
          child: SingleChildScrollView(
            child: Container(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                isWide ? 32 : 24,
                24,
                isWide ? 32 : 24,
                MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _buildSheetAvatar(
                          Theme.of(context).brightness == Brightness.dark),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              student.fullName,
                              style: TextStyle(
                                fontSize: isWide ? 22 : 20,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.email_outlined,
                                  size: 14,
                                  color:
                                  colorScheme.onSurface.withOpacity(0.6),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    student.email,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colorScheme.onSurface
                                          .withOpacity(0.7),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (isWide)
                    _buildWideDetailGrid(context)
                  else
                    _buildNarrowDetailList(context),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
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

  Widget _buildSheetAvatar(bool isDark) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primaryBlue.withOpacity(isDark ? 0.3 : 0.2),
            AppColors.accentPurple.withOpacity(isDark ? 0.25 : 0.15),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Text(
          _getInitials(student.fullName),
          style: TextStyle(
            color: AppColors.primaryBlue,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildNarrowDetailList(BuildContext context) {
    return Column(
      children: _detailEntries()
          .map((e) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _buildDetailRow(e.key, e.value, context),
      ))
          .toList(),
    );
  }

  Widget _buildWideDetailGrid(BuildContext context) {
    final entries = _detailEntries();
    final rows = <Widget>[];

    for (var i = 0; i < entries.length; i += 2) {
      final left = entries[i];
      final right = i + 1 < entries.length ? entries[i + 1] : null;

      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Expanded(
                  child: _buildDetailRow(left.key, left.value, context)),
              const SizedBox(width: 24),
              Expanded(
                child: right != null
                    ? _buildDetailRow(right.key, right.value, context)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  List<MapEntry<String, String>> _detailEntries() {
    return [
      MapEntry('Student ID', student.studentId),
      MapEntry('Level', student.academicLevelString),
      if (student.major != null) MapEntry('Major', student.major!),
      MapEntry('GPA', student.currentGpa?.toStringAsFixed(2) ?? 'N/A'),
      MapEntry('Credits Earned', '${student.totalCreditHoursEarned} hrs'),
      if (student.entryYear != null)
        MapEntry('Entry Year', student.entryYear!),
    ];
  }

  // ── shared helpers ─────────────────────────────────────────────────────────

  Color _getGpaColor(double? gpa) {
    if (gpa == null) return AppColors.tertiaryLightGray;
    if (gpa >= 3.5) return AppColors.accentGreen;
    if (gpa >= 3.0) return AppColors.primaryBlue;
    if (gpa >= 2.5) return AppColors.secondaryBlue;
    return AppColors.accentRed;
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _buildDetailRow(String label, String value, BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: colorScheme.onSurface.withOpacity(0.6),
            fontWeight: FontWeight.w500,
          ),
        ),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}