import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../Student/presentaion/blocs/attendace_bloc/attendance_cubit.dart';
import '../../../shared/utils/error_messages.dart';

class AttendanceHistoryScreen extends StatefulWidget {
  final String studentId;

  const AttendanceHistoryScreen({super.key, required this.studentId});

  @override
  State<AttendanceHistoryScreen> createState() => _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AttendanceCubit>().fetchStudentAttendance(widget.studentId);
    });
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AttendanceCubit>();
    // ✅ get isDark once
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final orangeColor = const Color(0xFFD97A27);

    return Scaffold(
      // ✅ removed hardcoded Colors.white — Scaffold uses theme automatically
      appBar: AppBar(
        elevation: 0,
        // ✅ transparent so scaffold background shows through
        backgroundColor: Colors.transparent,
        leading: IconButton(
          // ✅ icon color adapts to dark mode
          icon: Icon(Icons.arrow_back,
              color: isDark ? Colors.white : Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Attendance',
          style: TextStyle(
            // ✅ title color adapts
            color: isDark ? Colors.white : Colors.black,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Text(
              'Attendance Records',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                // ✅ heading color adapts
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(
                      _selectedDate == null
                          ? 'Filter by date'
                          : DateFormat('EEE, MMM d, y').format(_selectedDate!),
                    ),
                  ),
                ),
                if (_selectedDate != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => setState(() => _selectedDate = null),
                    tooltip: 'Clear date filter',
                    icon: const Icon(Icons.clear_rounded),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: BlocBuilder<AttendanceCubit, AttendanceState>(
                builder: (context, state) {
                  if (state is AttendanceLoading) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFD97A27),
                      ),
                    );
                  } else if (state is AttendanceLoaded) {
                    final records = _selectedDate == null
                        ? state.attendances
                        : state.attendances
                            .where((r) =>
                                _isSameDay(r.scanTime.toLocal(), _selectedDate!))
                            .toList();
                    if (records.isEmpty) {
                      return Center(
                        child: Text(
                          _selectedDate == null
                              ? "No attendance records found."
                              : "No attendance records for selected date.",
                          style: TextStyle(
                            fontSize: 16,
                            // ✅ empty state text adapts
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: records.length,
                      itemBuilder: (context, index) {
                        final r = records[index];
                        final formattedTime = DateFormat('yyyy-MM-dd – hh:mm a')
                            .format(r.scanTime.toLocal());
                        final isPresent = r.status.toLowerCase() == 'present';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            // ✅ card background adapts to dark mode
                            color:
                                isDark ? const Color(0xFF1E1E1E) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                // ✅ shadow adapts to dark mode
                                color: Colors.black
                                    .withOpacity(isDark ? 0.3 : 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: isPresent
                                  ? Colors.green.withOpacity(0.15)
                                  : Colors.red.withOpacity(0.15),
                              child: Icon(
                                isPresent ? Icons.check_circle : Icons.cancel,
                                color: isPresent ? Colors.green : Colors.red,
                                size: 28,
                              ),
                            ),
                            title: Text(
                              "Session: ${r.instanceId}",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                                // ✅ title text adapts
                                color: isDark ? Colors.white : Colors.black,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                "Scanned at: $formattedTime\nStatus: ${r.status}",
                                style: TextStyle(
                                  // ✅ subtitle text adapts
                                  color:
                                      isDark ? Colors.white54 : Colors.black54,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  } else if (state is AttendanceError) {
                    final msg = ErrorMessages.toUserMessage(state.message);
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.error_outline_rounded,
                                size: 48, color: Colors.red.shade400),
                            const SizedBox(height: 16),
                            Text(
                              msg,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black87,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 24),
                            FilledButton.icon(
                              onPressed: () =>
                                  cubit.fetchStudentAttendance(widget.studentId),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    );
                  } else {
                    return Center(
                      child: Text(
                        "Load attendance data...",
                        style: TextStyle(
                          // ✅ fallback text adapts
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: orangeColor,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        icon: const Icon(Icons.refresh, color: Colors.white),
        label: const Text(
          "Refresh",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: () => cubit.fetchStudentAttendance(widget.studentId),
      ),
    );
  }
}
