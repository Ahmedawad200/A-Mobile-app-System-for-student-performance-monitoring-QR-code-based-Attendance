import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../services/auth_service.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/teacher_style_snackbar.dart';
import '../widgets/custom_app_bar.dart';

/// Excel Grade Upload Screen - Upload grades from Excel sheet.
///
/// Expected Excel format (first row = headers):
/// - Student ID | Student Name | Midterm | Year Work | Final | (Lab - optional)
/// - Or: ID | Name | Midterm | Year Work | Final
/// - Column names are flexible (case-insensitive, partial match)
class ExcelGradeUploadScreen extends StatefulWidget {
  final String facultyId;
  final String role;

  const ExcelGradeUploadScreen({
    super.key,
    required this.facultyId,
    required this.role,
  });

  @override
  State<ExcelGradeUploadScreen> createState() => _ExcelGradeUploadScreenState();
}

class _ExcelGradeUploadScreenState extends State<ExcelGradeUploadScreen> {
  static const String _allGroupsValue = '__ALL_GROUPS__';
  final _supabase = Supabase.instance.client;

  List<Map<String, dynamic>> _courses = [];
  String? _selectedCourseBase;
  String? _selectedCourse;
  List<Map<String, dynamic>> _groupOptions = [];
  bool get _isTaRole =>
      widget.role == 'teacher_assistant' || widget.role == 'ta';
  bool _courseHasLab = false;
  bool _isLoading = false;
  String? _selectedFileName;
  List<Map<String, dynamic>> _parsedRows = [];
  String? _parseError;
  int _matchedCount = 0;
  int _unmatchedCount = 0;
  bool _uploadSuccess = false;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() => _isLoading = true);
    try {
      if (widget.role == 'faculty') {
        final response = await _supabase
            .from('lecturecourseoffering')
            .select(
                'lectureofferingid, coursecode, academicyear, semester, course(coursecode, coursename, haslab)')
            .eq('facultysnn', widget.facultyId);
        setState(() {
          _courses = List<Map<String, dynamic>>.from(response as List);
          _isLoading = false;
        });
      } else {
        final response = await _supabase
            .from('sectionta')
            .select(
                'sectionofferingid, sectioncourseoffering(sectionofferingid, coursecode, groupnumber, course(coursecode, coursename, haslab))')
            .eq('tasnn', widget.facultyId);
        setState(() {
          _courses = List<Map<String, dynamic>>.from(response as List);
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        showTeacherStyleSnackBar(context, ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    }
  }

  ({String id, Map<String, dynamic>? courseData}) _parseCourseRow(
      Map<String, dynamic> row) {
    if (widget.role == 'faculty') {
      return (
        id: row['lectureofferingid']?.toString() ?? '',
        courseData: row['course'] as Map<String, dynamic>?,
      );
    }
    final so = row['sectioncourseoffering'] as Map<String, dynamic>?;
    return (
      id: so?['sectionofferingid']?.toString() ?? '',
      courseData: so?['course'] as Map<String, dynamic>?,
    );
  }

  bool _parseHasLab(dynamic raw) {
    if (raw == null) return false;
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final v = raw.trim().toUpperCase();
      return v == 'YES' || v == 'TRUE' || v == '1';
    }
    return false;
  }

  String _groupTagFromOfferingId(String offeringId) {
    final normalized = offeringId.toUpperCase();
    final secMatch = RegExp(r'SEC\s*0*(\d+)').firstMatch(normalized);
    if (secMatch != null) return 'G${secMatch.group(1)}';
    final gMatch = RegExp(r'(^|-)G\s*0*(\d+)($|-)').firstMatch(normalized);
    if (gMatch != null) return 'G${gMatch.group(2)}';
    final parts = offeringId.split('-');
    final last = parts.isNotEmpty ? parts.last : '';
    return last.isEmpty ? offeringId : last;
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    if (!mounted) return;

    if (result == null || result.files.isEmpty) {
      return;
    }

    final file = result.files.first;
    if (file.bytes == null && file.path == null) {
      showTeacherStyleSnackBar(context, 'Could not read file', isError: true);
      return;
    }

    setState(() {
      _selectedFileName = file.name;
      _parsedRows = [];
      _parseError = null;
      _matchedCount = 0;
      _unmatchedCount = 0;
      _uploadSuccess = false;
    });

    List<int>? bytes = file.bytes;
    final path = file.path;
    if ((bytes == null || bytes.isEmpty) && path != null) {
      bytes = await File(path).readAsBytes();
    }

    final name = (file.name).toLowerCase();
    if (name.endsWith('.csv')) {
      try {
        final content = utf8.decode(bytes!);
        _parseCsv(content);
      } catch (e) {
        setState(() => _parseError = 'Could not read CSV: ${ErrorMessages.toUserMessage(e.toString())}');
      }
    } else {
      _parseExcel(bytes);
    }
  }

  void _parseExcel(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) {
      setState(() => _parseError = 'Could not read file content');
      return;
    }

    try {
      final excel = Excel.decodeBytes(bytes);
      if (excel.tables.isEmpty) {
        setState(() => _parseError = 'No sheets found in Excel file');
        return;
      }

      final sheet = excel.tables.values.first;
      if (sheet.rows.isEmpty) {
        setState(() => _parseError = 'Sheet is empty');
        return;
      }

      // First row = headers, rest = data rows
      final headerRow = sheet.rows.first;
      final headers = headerRow.map((c) => _cellToString(c)).toList();
      final dataRows = [
        for (int r = 1; r < sheet.rows.length; r++) List<dynamic>.from(sheet.rows[r]),
      ];
      final rows = _buildRowsFromHeaders(headers, dataRows, _cellToString, _cellToDouble);
      if (rows == null) {
        return;
      }
      setState(() {
        _parsedRows = rows;
        _parseError = null;
      });
    } catch (e) {
      setState(() => _parseError = 'Error parsing Excel: ${ErrorMessages.toUserMessage(e.toString())}');
    }
  }

  void _parseCsv(String content) {
    try {
      final list = const CsvToListConverter().convert(content);
      if (list.isEmpty) {
        setState(() => _parseError = 'CSV file is empty');
        return;
      }
      final headerRow = list.first;
      final headers = headerRow.map((c) => c?.toString().trim() ?? '').toList();
      final dataRows = list.length > 1 ? list.sublist(1) : <List<dynamic>>[];
      final rows = _buildRowsFromHeaders(headers, dataRows, _cellToStringCsv, _cellToDoubleCsv);
      if (rows == null) {
        return; // _parseError already set
      }
      setState(() {
        _parsedRows = rows;
        _parseError = null;
      });
    } catch (e) {
      setState(() => _parseError = 'Error parsing CSV: ${ErrorMessages.toUserMessage(e.toString())}');
    }
  }

  /// Shared row builder: [headers] and rows of cells. Returns null and sets _parseError on validation failure.
  List<Map<String, dynamic>>? _buildRowsFromHeaders(
    List<String> headers,
    List<List<dynamic>> dataRows,
    String Function(dynamic) cellToString,
    double? Function(dynamic) cellToDouble,
  ) {
    int colId = -1, colName = -1, colMidterm = -1, colYearWork = -1, colFinal = -1, colLab = -1;
    for (int i = 0; i < headers.length; i++) {
      final h = headers[i].toLowerCase();
      if (h.contains('id') && !h.contains('midterm') && colId < 0) {
        colId = i;
      } else if ((h.contains('name') || h.contains('student')) && colName < 0) {
        colName = i;
      } else if (h.contains('midterm') || h == 'mid') {
        colMidterm = i;
      } else if (h.contains('year') || h.contains('yearwork') || h.contains('assignment') || h.contains('attendance')) {
        colYearWork = i;
      } else if (h.contains('final') || h.contains('exam')) {
        colFinal = i;
      } else if (h.contains('lab')) {
        colLab = i;
      }
    }
    if (colId < 0) {
      setState(() => _parseError = 'Could not find "Student ID" or "ID" column');
      return null;
    }
    if (colMidterm < 0 || colFinal < 0) {
      setState(() => _parseError = 'Could not find "Midterm" and "Final" columns');
      return null;
    }
    if (colYearWork < 0) {
      colYearWork = colMidterm;
    }

    final rows = <Map<String, dynamic>>[];
    for (final row in dataRows) {
      if (row.isEmpty) {
        continue;
      }
      final id = cellToString(row.length > colId ? row[colId] : null).trim();
      if (id.isEmpty) {
        continue;
      }
      final name = colName >= 0 && row.length > colName ? cellToString(row[colName]).trim() : '';
      final midterm = cellToDouble(row.length > colMidterm ? row[colMidterm] : null);
      final yearWork = cellToDouble(row.length > colYearWork ? row[colYearWork] : null);
      final finalExam = cellToDouble(row.length > colFinal ? row[colFinal] : null);
      final lab = colLab >= 0 && row.length > colLab ? cellToDouble(row[colLab]) : null;
      rows.add({
        'studentId': id,
        'studentName': name,
        'midterm': midterm ?? 0,
        'yearWork': yearWork ?? 0,
        'finalExam': finalExam ?? 0,
        'lab': lab,
      });
    }
    return rows;
  }

  String _cellToStringCsv(dynamic cell) {
    if (cell == null) {
      return '';
    }
    if (cell is num) {
      return cell.toString();
    }
    return cell.toString().trim();
  }

  double? _cellToDoubleCsv(dynamic cell) {
    if (cell == null) {
      return null;
    }
    if (cell is num) {
      return cell.toDouble();
    }
    return double.tryParse(cell.toString().trim());
  }

  String _cellToString(dynamic cell) {
    if (cell == null) {
      return '';
    }
    try {
      final v = _getCellValue(cell);
      if (v == null) {
        return '';
      }
      final typeName = v.runtimeType.toString();
      if (typeName == 'TextCellValue') {
        final span = (v as dynamic).value;
        return span != null ? (span as InlineSpan).toPlainText() : '';
      }
      if (typeName == 'IntCellValue') {
        return (v as dynamic).value.toString();
      }
      if (typeName == 'DoubleCellValue') {
        return (v as dynamic).value.toString();
      }
      return v.toString();
    } catch (_) {
      return cell.toString();
    }
  }

  double? _cellToDouble(dynamic cell) {
    if (cell == null) {
      return null;
    }
    try {
      final v = _getCellValue(cell);
      if (v == null) {
        return null;
      }
      final typeName = v.runtimeType.toString();
      if (typeName == 'DoubleCellValue') {
        return (v as dynamic).value as double;
      }
      if (typeName == 'IntCellValue') {
        return (v as dynamic).value.toDouble();
      }
      if (typeName == 'TextCellValue') {
        final span = (v as dynamic).value;
        return double.tryParse(
            span != null ? (span as InlineSpan).toPlainText() : '');
      }
      return double.tryParse(v.toString());
    } catch (_) {
      return double.tryParse(cell.toString());
    }
  }

  dynamic _getCellValue(dynamic cell) {
    try {
      return (cell as dynamic).value ?? cell;
    } catch (_) {
      return cell;
    }
  }

  Future<void> _submitGrades() async {
    if (widget.role != 'faculty' && !_isTaRole) {
      showTeacherStyleSnackBar(context, 'This role is not allowed to upload grades.', isError: true);
      return;
    }
    if (_selectedCourse == null) {
      showTeacherStyleSnackBar(context, 'Please select a course first.', isError: true);
      return;
    }
    if (_parsedRows.isEmpty) {
      showTeacherStyleSnackBar(context, 'No grades to upload. Pick an Excel file first.', isError: true);
      return;
    }
    final canProceed = await AuthService.canRunSensitiveAction();
    if (!canProceed) {
      if (!mounted) return;
      showTeacherStyleSnackBar(
        context,
        'Session confirmation required. Please login again before grade upload.',
        isError: true,
      );
      return;
    }
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      final bool allGroupsSelected = _selectedCourse == _allGroupsValue;
      final offeringIds = _groupOptions
          .map((r) => _parseCourseRow(r).id)
          .where((id) => id.isNotEmpty)
          .toList();

      // Get enrolled students for selected offering/group(s).
      final enrollmentQuery = _supabase
          .from('lectureenrollment')
          .select('lectureofferingid, studentid, student(studentid, fullname)');

      final enrollmentResponse = allGroupsSelected
          ? await enrollmentQuery.inFilter('lectureofferingid', offeringIds)
          : await enrollmentQuery.eq('lectureofferingid', _selectedCourse!);
      if (!mounted) return;

      final enrollments =
          List<Map<String, dynamic>>.from(enrollmentResponse as List);
      final enrolledMap =
          <String, String>{}; // id/code -> actual studentId for DB
      final enrolledOfferingByStudentId = <String, String>{};
      for (var e in enrollments) {
        final studentId = e['studentid']?.toString() ?? '';
        if (studentId.isEmpty) {
          continue;
        }
        final offeringId = e['lectureofferingid']?.toString() ?? '';
        if (offeringId.isNotEmpty) {
          // student should belong to one lecture offering in this course context.
          enrolledOfferingByStudentId[studentId] = offeringId;
        }
        final student = e['student'] as Map<String, dynamic>?;
        final studentCode = student?['studentid']?.toString() ?? studentId;
        enrolledMap[studentId] = studentId;
        enrolledMap[studentCode] = studentId;
        enrolledMap[_normalizeId(studentCode)] = studentId;
        enrolledMap[_normalizeId(studentId)] = studentId;
      }

      final gradeUpdates = <Map<String, dynamic>>[];
      int matched = 0, unmatched = 0;

      for (var row in _parsedRows) {
        final excelId = row['studentId']?.toString().trim() ?? '';
        final normalized = _normalizeId(excelId);
        final actualStudentId = enrolledMap[normalized] ?? enrolledMap[excelId];

        if (actualStudentId == null) {
          unmatched++;
          continue;
        }
        matched++;

        final midterm = (row['midterm'] as num?)?.toDouble() ?? 0;
        final yearWork = (row['yearWork'] as num?)?.toDouble() ?? 0;
        final finalExam = (row['finalExam'] as num?)?.toDouble() ?? 0;
        final lab = row['lab'] != null ? (row['lab'] as num).toDouble() : null;

        double rawTotal = midterm + yearWork + finalExam;
        if (lab != null && _courseHasLab) {
          rawTotal += lab;
        }

        final maxPossible =
            20 + 20 + (_courseHasLab ? 60 : 60) + (_courseHasLab ? 10 : 0);
        final totalGrade = maxPossible > 0 ? (rawTotal / maxPossible) * 100 : 0;

        final gradeData = <String, dynamic>{
          'studentid': actualStudentId,
          'lectureofferingid': allGroupsSelected
              ? (enrolledOfferingByStudentId[actualStudentId] ??
                  (offeringIds.isNotEmpty ? offeringIds.first : null))
              : _selectedCourse,
          'midterm': midterm,
          'yearwork': yearWork,
          'finalexam': finalExam,
          'totalgrade': totalGrade,
        };
        if (lab != null && _courseHasLab) {
          gradeData['labscore'] = lab;
        }
        if (gradeData['lectureofferingid'] == null) {
          unmatched++;
          continue;
        }
        gradeUpdates.add(gradeData);
      }

      if (gradeUpdates.isEmpty) {
        setState(() => _isLoading = false);
        showTeacherStyleSnackBar(context,
            'No matching students found. Check Student ID column matches enrolled students.',
            isError: true);
        return;
      }

      await _supabase.from('evaluationsheet').upsert(
            gradeUpdates,
            onConflict: 'studentid,lectureofferingid',
          );
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _matchedCount = matched;
        _unmatchedCount = unmatched;
        _uploadSuccess = true;
      });

      if (mounted) {
        showTeacherStyleSnackBar(context,
          'Uploaded grades for $matched student(s)${unmatched > 0 ? '. $unmatched row(s) could not be matched.' : ''}',
        );
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        showTeacherStyleSnackBar(context,
          'Upload failed: ${ErrorMessages.toUserMessage(e.toString())}',
          isError: true,
        );
      }
    }
  }

  void _resetAfterSuccess() {
    setState(() {
      _uploadSuccess = false;
      _matchedCount = 0;
      _unmatchedCount = 0;
    });
  }

  String _normalizeId(String id) {
    final digits = id.replaceAll(RegExp(r'\D'), '');
    if (digits.isNotEmpty) {
      return digits;
    }
    return id.toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: const CustomAppBar(title: 'Upload Grades from Excel / CSV'),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : _uploadSuccess
              ? _buildSuccessView(colorScheme, isDark)
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildStepIndicator(colorScheme),
                      const SizedBox(height: 20),
                      _buildFormatInfo(colorScheme, isDark),
                      const SizedBox(height: 24),
                      _buildCourseSelection(colorScheme, isDark),
                      if (_selectedCourse == null) ...[
                        const SizedBox(height: 8),
                        _buildHintCard('Select a course above first, then choose your Excel or CSV file.', colorScheme),
                        const SizedBox(height: 16),
                      ],
                      const SizedBox(height: 8),
                      _buildFilePicker(colorScheme, isDark),
                      if (_parseError != null) ...[
                        const SizedBox(height: 12),
                        _buildErrorCard(_parseError!),
                      ],
                      if (_parsedRows.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        _buildPreviewCard(colorScheme, isDark),
                        const SizedBox(height: 24),
                        _buildSubmitButton(),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _buildStepIndicator(ColorScheme colorScheme) {
    final step1 = _selectedCourse != null;
    final step2 = _parsedRows.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _stepChip('1', 'Course', step1, colorScheme),
          const SizedBox(width: 8),
          _stepChip('2', 'File', step2, colorScheme),
          const SizedBox(width: 8),
          _stepChip('3', 'Upload', false, colorScheme),
        ],
      ),
    );
  }

  Widget _stepChip(String num, String label, bool done, ColorScheme colorScheme) {
    return Expanded(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: done ? AppColors.accentGreen : AppColors.primaryBlue.withOpacity(0.3),
            child: done
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : Text(num, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurface.withOpacity(done ? 1 : 0.7),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHintCard(String text, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.lightbulb_outline, size: 20, color: AppColors.primaryBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: colorScheme.onSurface.withOpacity(0.85)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView(ColorScheme colorScheme, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 24),
          Icon(Icons.check_circle_rounded, size: 72, color: AppColors.accentGreen),
          const SizedBox(height: 16),
          Text(
            'Grades uploaded successfully',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? colorScheme.surface : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.accentGreen.withOpacity(0.3)),
            ),
            child: Column(
              children: [
                _successRow('Matched', '$_matchedCount student(s)', colorScheme),
                if (_unmatchedCount > 0) _successRow('Unmatched', '$_unmatchedCount row(s) not in course', colorScheme),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                _resetAfterSuccess();
              },
              icon: const Icon(Icons.add_chart_rounded, size: 22),
              label: const Text('Upload another file'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Back to Grade Entry', style: TextStyle(color: AppColors.primaryBlue, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _successRow(String label, String value, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 14, color: colorScheme.onSurface.withOpacity(0.8))),
          Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorScheme.onSurface)),
        ],
      ),
    );
  }

  Widget _buildFormatInfo(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.table_chart_outlined,
                  color: AppColors.primaryBlue, size: 24),
              const SizedBox(width: 12),
              Text(
                'Expected Excel Format',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Supports .xlsx, .xls, and .csv. First row = headers. Column order doesn\'t matter; headers are matched by name.\n\n'
            'Required columns:\n'
            '• Student ID (or ID) — e.g. CMP-0101746\n'
            '• Student Name (optional)\n'
            '• Midterm (max 20)\n'
            '• Year Work (max 20)\n'
            '• Final (max 60, or 50 if course has lab)\n'
            '• Lab (optional, max 10, if course has lab)',
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurface.withOpacity(0.8),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseSelection(ColorScheme colorScheme, bool isDark) {
    final isTA = _isTaRole;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTA ? 'Select Section' : 'Select Course',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _selectedCourseBase,
          decoration: InputDecoration(
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.primaryBlue, width: 2)),
            hintText: isTA ? 'Choose a section' : 'Choose a course',
            filled: true,
            fillColor: isDark ? colorScheme.surface : Colors.white,
          ),
          dropdownColor: colorScheme.surface,
          items: (() {
            final seen = <String>{};
            final entries = <DropdownMenuItem<String>>[];
            for (final row in _courses) {
              final parsed = _parseCourseRow(row);
              final code = parsed.courseData?['coursecode']?.toString() ?? '';
              final name =
                  parsed.courseData?['coursename']?.toString() ?? 'Unknown';
              if (code.isEmpty || !seen.add(code)) continue;
              entries.add(
                DropdownMenuItem<String>(
                  value: code,
                  child: Text(
                    '$code - $name',
                    style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
                  ),
                ),
              );
            }
            return entries;
          })(),
          onChanged: (value) {
            setState(() {
              _selectedCourseBase = value;
              _groupOptions = _courses.where((row) {
                return (_parseCourseRow(row).courseData?['coursecode']
                            ?.toString() ??
                        '') ==
                    value;
              }).toList();
              if (_groupOptions.length > 1) {
                _selectedCourse = _allGroupsValue;
                _courseHasLab = _parseHasLab(
                  _parseCourseRow(_groupOptions.first).courseData?['haslab'],
                );
              } else if (_groupOptions.length == 1) {
                final parsed = _parseCourseRow(_groupOptions.first);
                _selectedCourse = parsed.id.isNotEmpty ? parsed.id : null;
                _courseHasLab = _parseHasLab(parsed.courseData?['haslab']);
              } else {
                _selectedCourse = null;
                _courseHasLab = false;
              }
              _selectedFileName = null;
              _parsedRows = [];
              _parseError = null;
              _matchedCount = 0;
              _unmatchedCount = 0;
              _uploadSuccess = false;
            });
          },
        ),
        if (_selectedCourseBase != null && _groupOptions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            isTA ? 'Section Groups' : 'Course Groups',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.25)),
              color: isDark ? colorScheme.surface : Colors.white,
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ..._groupOptions
                    .map((row) => _groupTagFromOfferingId(_parseCourseRow(row).id))
                    .toSet()
                    .map((g) => Chip(label: Text(g))),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFilePicker(ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Excel File',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickFile,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? colorScheme.surface : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.upload_file_rounded,
                      color: AppColors.primaryBlue, size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedFileName ?? 'Tap to pick .xlsx, .xls, or .csv file',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (_parsedRows.isNotEmpty)
                        Text(
                          '${_parsedRows.length} rows parsed',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.accentGreen,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right,
                    color: colorScheme.onSurface.withOpacity(0.5)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorCard(String error) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accentRed.withOpacity(0.15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accentRed.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: AppColors.accentRed, size: 24),
          const SizedBox(width: 12),
          Expanded(
              child: Text(error,
                  style: const TextStyle(color: Colors.red, fontSize: 14))),
        ],
      ),
    );
  }

  Widget _buildPreviewCard(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Preview (${_parsedRows.length} rows)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              if (_matchedCount > 0 || _unmatchedCount > 0)
                Text(
                  'Matched: $_matchedCount, Unmatched: $_unmatchedCount',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurface.withOpacity(0.7),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ..._parsedRows.take(5).map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${r['studentId']} | ${r['studentName']} | M:${r['midterm']} YW:${r['yearWork']} F:${r['finalExam']}',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurface.withOpacity(0.8),
                    fontFamily: 'monospace',
                  ),
                ),
              )),
          if (_parsedRows.length > 5)
            Text(
              '... and ${_parsedRows.length - 5} more',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    final canSubmit = _selectedCourse != null && _parsedRows.isNotEmpty;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: canSubmit ? _submitGrades : null,
        icon: const Icon(Icons.cloud_upload_rounded),
        label: Text(
          'Upload Grades (${_parsedRows.length} students)',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accentGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
      ),
    );
  }
}
