import 'package:flutter/material.dart';

/// Grade fields matching the `evaluationsheet` table columns:
/// midterm, labscore, finalexam, assignments, quizzes,
/// lecture_attendance, section_attendance
/// (totalgrade, lettergrade, gradepoint are computed — read-only display)
///
/// NOTE: maxScore values are NOT enforced by the database (all columns are
/// plain `numeric`). Pass them from your grading policy configuration.
class GradeEntryCard extends StatelessWidget {
  final String studentName;
  final String studentId;

  // Editable fields → evaluationsheet columns
  final String midterm;
  final String labScore;
  final String finalExam;
  final String assignments;
  final String quizzes;
  final String lectureAttendance;
  final String sectionAttendance;

  // Computed / read-only fields (calculated server-side or by parent)
  final String? totalGrade;
  final String? letterGrade;
  final String? gradePoint;

  // Callbacks
  final Function(String) onMidtermChanged;
  final Function(String) onLabScoreChanged;
  final Function(String) onFinalExamChanged;
  final Function(String) onAssignmentsChanged;
  final Function(String) onQuizzesChanged;
  final Function(String) onLectureAttendanceChanged;
  final Function(String) onSectionAttendanceChanged;

  /// Whether this course has a lab (course.haslab == 'YES')
  final bool hasLab;

  /// Max scores — NOT from DB constraints (schema uses plain numeric).
  /// Pass these from your institution's grading policy. null = no enforcement.
  final double? maxMidterm;
  final double? maxFinalExam;
  final double? maxLabScore;
  final double? maxAssignments;
  final double? maxQuizzes;
  final double? maxLectureAttendance;
  final double? maxSectionAttendance;

  const GradeEntryCard({
    super.key,
    required this.studentName,
    required this.studentId,
    required this.midterm,
    required this.labScore,
    required this.finalExam,
    required this.assignments,
    required this.quizzes,
    required this.lectureAttendance,
    required this.sectionAttendance,
    this.totalGrade,
    this.letterGrade,
    this.gradePoint,
    required this.onMidtermChanged,
    required this.onLabScoreChanged,
    required this.onFinalExamChanged,
    required this.onAssignmentsChanged,
    required this.onQuizzesChanged,
    required this.onLectureAttendanceChanged,
    required this.onSectionAttendanceChanged,
    this.hasLab = false,
    this.maxMidterm,
    this.maxFinalExam,
    this.maxLabScore,
    this.maxAssignments,
    this.maxQuizzes,
    this.maxLectureAttendance,
    this.maxSectionAttendance,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withOpacity(0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.2 : 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Student header ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFD88A2D).withOpacity(isDark ? 0.2 : 0.08),
              borderRadius:
              const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xFFD88A2D).withOpacity(0.2),
                  child: Text(
                    studentName.isNotEmpty ? studentName[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Color(0xFFD88A2D),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        studentName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'ID: $studentId',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurface.withOpacity(0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                if (letterGrade != null && letterGrade!.isNotEmpty)
                  _LetterGradeBadge(letter: letterGrade!, gradePoint: gradePoint),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Exams ──────────────────────────────────────────────────
                const _SectionLabel(label: 'EXAMS'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _GradeInputField(
                        label: 'Midterm',
                        // DB column: midterm (numeric)
                        value: midterm,
                        onChanged: onMidtermChanged,
                        hint: maxMidterm != null ? '0–${maxMidterm!.toInt()}' : 'e.g. 25',
                        maxScore: maxMidterm,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _GradeInputField(
                        label: 'Final Exam',
                        // DB column: finalexam (numeric)
                        value: finalExam,
                        onChanged: onFinalExamChanged,
                        hint: maxFinalExam != null ? '0–${maxFinalExam!.toInt()}' : 'e.g. 40',
                        maxScore: maxFinalExam,
                      ),
                    ),
                    // Only rendered when course.haslab == 'YES'
                    if (hasLab) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: _GradeInputField(
                          label: 'Lab Score',
                          // DB column: labscore (numeric)
                          value: labScore,
                          onChanged: onLabScoreChanged,
                          hint: maxLabScore != null ? '0–${maxLabScore!.toInt()}' : 'e.g. 10',
                          maxScore: maxLabScore,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 16),

                // ── Coursework ─────────────────────────────────────────────
                const _SectionLabel(label: 'COURSEWORK'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _GradeInputField(
                        label: 'Assignments',
                        // DB column: assignments (numeric)
                        value: assignments,
                        onChanged: onAssignmentsChanged,
                        hint: maxAssignments != null ? '0–${maxAssignments!.toInt()}' : 'e.g. 10',
                        maxScore: maxAssignments,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _GradeInputField(
                        label: 'Quizzes',
                        // DB column: quizzes (numeric)
                        value: quizzes,
                        onChanged: onQuizzesChanged,
                        hint: maxQuizzes != null ? '0–${maxQuizzes!.toInt()}' : 'e.g. 10',
                        maxScore: maxQuizzes,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // ── Attendance ─────────────────────────────────────────────
                const _SectionLabel(label: 'ATTENDANCE'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _GradeInputField(
                        label: 'Lecture Attendance',
                        // DB column: lecture_attendance (numeric)
                        value: lectureAttendance,
                        onChanged: onLectureAttendanceChanged,
                        hint: maxLectureAttendance != null ? '0–${maxLectureAttendance!.toInt()}' : 'e.g. 5',
                        maxScore: maxLectureAttendance,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _GradeInputField(
                        label: 'Section Attendance',
                        // DB column: section_attendance (numeric)
                        value: sectionAttendance,
                        onChanged: onSectionAttendanceChanged,
                        hint: maxSectionAttendance != null ? '0–${maxSectionAttendance!.toInt()}' : 'e.g. 5',
                        maxScore: maxSectionAttendance,
                      ),
                    ),
                  ],
                ),

                // ── Total grade (read-only) ────────────────────────────────
                // DB columns: totalgrade, lettergrade, gradepoint (all computed)
                if (totalGrade != null && totalGrade!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _TotalGradeRow(
                    totalGrade: totalGrade!,
                    letterGrade: letterGrade,
                    gradePoint: gradePoint,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Supporting widgets ─────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: const Color(0xFFD88A2D),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
            letterSpacing: 1.0,
          ),
        ),
      ],
    );
  }
}

class _LetterGradeBadge extends StatelessWidget {
  final String letter;
  final String? gradePoint;
  const _LetterGradeBadge({required this.letter, this.gradePoint});

  Color _gradeColor() {
    if (letter.startsWith('A')) return const Color(0xFF22C55E);
    if (letter.startsWith('B')) return const Color(0xFF3B82F6);
    if (letter.startsWith('C')) return const Color(0xFFF59E0B);
    if (letter.startsWith('D')) return const Color(0xFFEF4444);
    return const Color(0xFF9CA3AF);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _gradeColor().withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _gradeColor().withOpacity(0.4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            letter,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: _gradeColor(),
            ),
          ),
          if (gradePoint != null)
            Text(gradePoint!, style: TextStyle(fontSize: 10, color: _gradeColor())),
        ],
      ),
    );
  }
}

class _TotalGradeRow extends StatelessWidget {
  final String totalGrade;
  final String? letterGrade;
  final String? gradePoint;

  const _TotalGradeRow({
    required this.totalGrade,
    this.letterGrade,
    this.gradePoint,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFD88A2D).withOpacity(isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD88A2D).withOpacity(0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Total Grade',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: Color(0xFFD88A2D),
            ),
          ),
          Row(
            children: [
              Text(
                totalGrade,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Color(0xFFD88A2D),
                ),
              ),
              if (letterGrade != null) ...[
                const SizedBox(width: 8),
                Text(
                  '($letterGrade)',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: const Color(0xFFD88A2D).withOpacity(0.8),
                  ),
                ),
              ],
              if (gradePoint != null) ...[
                const SizedBox(width: 4),
                Text(
                  '· GPA: $gradePoint',
                  style: TextStyle(
                    fontSize: 12,
                    color: const Color(0xFFD88A2D).withOpacity(0.7),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ── Grade input field ──────────────────────────────────────────────────────────

class _GradeInputField extends StatefulWidget {
  final String label;
  final String value;
  final Function(String) onChanged;
  final String hint;
  final double? maxScore; // null = no upper-bound enforcement

  const _GradeInputField({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.hint,
    this.maxScore,
  });

  @override
  State<_GradeInputField> createState() => _GradeInputFieldState();
}

class _GradeInputFieldState extends State<_GradeInputField> {
  late TextEditingController _controller;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(_GradeInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _validate(String text) {
    if (text.isEmpty) {
      setState(() => _hasError = false);
      widget.onChanged(text);
      return;
    }
    final parsed = double.tryParse(text);
    if (parsed == null || parsed < 0) {
      setState(() => _hasError = true);
      return;
    }
    final overMax = widget.maxScore != null && parsed > widget.maxScore!;
    setState(() => _hasError = overMax);
    if (!overMax) widget.onChanged(text);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                widget.label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: colorScheme.onSurface.withOpacity(0.75),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.maxScore != null)
              Text(
                '/ ${widget.maxScore!.toInt()}',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurface.withOpacity(0.4),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          controller: _controller,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(
              color: colorScheme.onSurface.withOpacity(0.3),
              fontSize: 13,
            ),
            filled: true,
            fillColor: _hasError
                ? const Color(0xFFEF4444).withOpacity(0.08)
                : (isDark ? colorScheme.surfaceContainerHighest : const Color(0xFFF8F8F8)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: _hasError
                    ? const Color(0xFFEF4444).withOpacity(0.5)
                    : colorScheme.outline.withOpacity(0.15),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: _hasError ? const Color(0xFFEF4444) : const Color(0xFFD88A2D),
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            errorText: _hasError
                ? (widget.maxScore != null ? 'Max ${widget.maxScore!.toInt()}' : 'Invalid')
                : null,
            errorStyle: const TextStyle(fontSize: 10, height: 1),
          ),
          style: TextStyle(
            color: colorScheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          onChanged: _validate,
        ),
      ],
    );
  }
}