// import 'package:flutter/cupertino.dart';
// import 'package:flutter/material.dart';
// import 'package:intl/intl.dart';
//
// import '../../generate code offline/offline_live_attendance_cubit.dart';
// import '../../shared/utils/app_colors.dart';
// import '../services/pdf_generation_service.dart';
// import 'PastSession.dart';
// import 'PastSessionsDataSource.dart';
//
// class _DetailContent extends StatefulWidget {
//   final PastSession session;
//   final PastSessionsDataSource dataSource;
//   final String facultyName;
//   final bool isDialog;
//   final ScrollController? scrollController;
//
//   const _DetailContent({
//     required this.session,
//     required this.dataSource,
//     required this.facultyName,
//     this.isDialog = false,
//     this.scrollController,
//   });
//
//   @override
//   State<_DetailContent> createState() => _DetailContentState();
// }
//
// class _DetailContentState extends State<_DetailContent> {
//   List<AttendanceRecord> _records = [];
//   bool _isLoading = true;
//   String? _error;
//
//   @override
//   void initState() {
//     super.initState();
//     _load();
//   }
//
//   Future<void> _load() async {
//     try {
//       final r = await widget.dataSource.getAttendanceForSession(
//           widget.session.instanceId, widget.session.sessionType);
//       if (mounted)
//         setState(() {
//           _records = r;
//           _isLoading = false;
//         });
//     } catch (e) {
//       if (mounted)
//         setState(() {
//           _error = e.toString();
//           _isLoading = false;
//         });
//     }
//   }
//
//   Future<void> _generateReport() async {
//     if (_records.isEmpty) {
//       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
//           content: Text('No attendance records to generate a report from.'),
//           backgroundColor: Colors.orange));
//       return;
//     }
//     try {
//       showDialog(
//           context: context,
//           barrierDismissible: false,
//           builder: (_) => const Center(child: CircularProgressIndicator()));
//
//       final list = _records
//           .map((r) => {
//         'name': r.studentName,
//         'code': r.studentCode,
//         'time': r.scanTime,
//         'status': r.isPresent ? 'Present' : 'Absent',
//       })
//           .toList();
//
//       final pdf = await PdfGenerationService.generateAttendanceReport(
//         courseTitle: widget.session.courseTitle,
//         courseCode: widget.session.courseCode,
//         sessionId: widget.session.instanceId,
//         instructorName: widget.facultyName,
//         date: widget.session.meetingDate,
//         totalScans: _records.length,
//         attendanceList: list,
//       );
//
//       if (!mounted) return;
//       Navigator.pop(context);
//       _showExportSheet(pdf, list);
//     } catch (e) {
//       if (mounted) Navigator.pop(context);
//       ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
//     }
//   }
//
//   void _showExportSheet(dynamic pdf, List<Map<String, dynamic>> list) {
//     final isDark = Theme.of(context).brightness == Brightness.dark;
//     showModalBottomSheet(
//       context: context,
//       backgroundColor: Colors.transparent,
//       builder: (_) => Container(
//         padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
//         decoration: BoxDecoration(
//           color: isDark ? Theme.of(context).colorScheme.surface : Colors.white,
//           borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(children: [
//               Container(
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                     gradient: AppColors.primaryGradient,
//                     borderRadius: BorderRadius.circular(12)),
//                 child: const Icon(Icons.file_download_rounded,
//                     color: Colors.white, size: 20),
//               ),
//               const SizedBox(width: 12),
//               const Text('Export Report',
//                   style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
//             ]),
//             const SizedBox(height: 18),
//             _exportRow(Icons.print_rounded, 'Print PDF', 'Send to printer',
//                 const Color(0xFFD88A2D), isDark, () {
//                   Navigator.pop(context);
//                   PdfGenerationService.printReport(pdf);
//                 }),
//             const SizedBox(height: 10),
//             _exportRow(Icons.picture_as_pdf_rounded, 'Share PDF',
//                 'Share via apps', AppColors.primaryBlue, isDark, () {
//                   Navigator.pop(context);
//                   PdfGenerationService.sharePdf(pdf,
//                       'attendance_${widget.session.courseCode}_${DateFormat('yyyyMMdd').format(widget.session.meetingDate)}.pdf');
//                 }),
//             const SizedBox(height: 10),
//             _exportRow(Icons.table_chart_rounded, 'Export Excel',
//                 'Spreadsheet format', Colors.green[700]!, isDark, () async {
//                   Navigator.pop(context);
//                   await PdfGenerationService.shareExcel(
//                     courseTitle: widget.session.courseTitle,
//                     courseCode: widget.session.courseCode,
//                     sessionId: widget.session.instanceId,
//                     instructorName: widget.facultyName,
//                     date: widget.session.meetingDate,
//                     attendanceList: list,
//                   );
//                 }),
//           ],
//         ),
//       ),
//     );
//   }
//
//   Widget _exportRow(IconData icon, String label, String sub, Color color,
//       bool isDark, VoidCallback onTap) {
//     return InkWell(
//       onTap: onTap,
//       borderRadius: BorderRadius.circular(14),
//       child: Container(
//         padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
//         decoration: BoxDecoration(
//           color: color.withOpacity(isDark ? 0.12 : 0.06),
//           borderRadius: BorderRadius.circular(14),
//           border: Border.all(color: color.withOpacity(0.25)),
//         ),
//         child: Row(children: [
//           Container(
//             padding: const EdgeInsets.all(9),
//             decoration: BoxDecoration(
//                 color: color.withOpacity(0.15),
//                 borderRadius: BorderRadius.circular(10)),
//             child: Icon(icon, color: color, size: 20),
//           ),
//           const SizedBox(width: 14),
//           Expanded(
//               child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(label,
//                         style: TextStyle(
//                             fontWeight: FontWeight.bold,
//                             fontSize: 14,
//                             color: color)),
//                     Text(sub,
//                         style:
//                         TextStyle(fontSize: 11, color: color.withOpacity(0.7))),
//                   ])),
//           Icon(Icons.chevron_right_rounded, color: color.withOpacity(0.5)),
//         ]),
//       ),
//     );
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final isDark = Theme.of(context).brightness == Brightness.dark;
//     final cs = Theme.of(context).colorScheme;
//     final s = widget.session;
//     final isLecture = s.sessionType == 'lecture';
//     final accent = isLecture ? AppColors.primaryBlue : AppColors.accentPurple;
//     final w = MediaQuery.of(context).size.width;
//     final isSmall = w < _BP.mobile;
//
//     return Column(
//       children: [
//         if (!widget.isDialog)
//           Center(
//             child: Container(
//               margin: const EdgeInsets.only(top: 12, bottom: 8),
//               width: 40,
//               height: 4,
//               decoration: BoxDecoration(
//                   color: Colors.grey[300],
//                   borderRadius: BorderRadius.circular(2)),
//             ),
//           )
//         else
//           Align(
//             alignment: Alignment.topRight,
//             child: Padding(
//               padding: const EdgeInsets.fromLTRB(0, 10, 10, 0),
//               child: IconButton(
//                 onPressed: () => Navigator.pop(context),
//                 icon: Container(
//                   padding: const EdgeInsets.all(6),
//                   decoration: BoxDecoration(
//                       color: Colors.grey.withOpacity(0.12),
//                       shape: BoxShape.circle),
//                   child: const Icon(Icons.close, size: 18),
//                 ),
//               ),
//             ),
//           ),
//         Padding(
//           padding: EdgeInsets.fromLTRB(20, widget.isDialog ? 2 : 8, 20, 0),
//           child: Row(children: [
//             Container(
//               padding: const EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 gradient: LinearGradient(colors: [
//                   accent.withOpacity(0.2),
//                   accent.withOpacity(0.08),
//                 ]),
//                 borderRadius: BorderRadius.circular(14),
//               ),
//               child: Icon(
//                   isLecture ? Icons.school_rounded : Icons.groups_2_rounded,
//                   color: accent,
//                   size: 26),
//             ),
//             const SizedBox(width: 14),
//             Expanded(
//                 child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(s.courseTitle,
//                           style: TextStyle(
//                               fontSize: isSmall ? 15 : 17,
//                               fontWeight: FontWeight.bold),
//                           maxLines: 2,
//                           overflow: TextOverflow.ellipsis),
//                       const SizedBox(height: 4),
//                       Text(
//                         '${s.courseCode}  •  ${DateFormat('EEE, MMM d, yyyy').format(s.meetingDate)}',
//                         style: TextStyle(
//                             fontSize: 13, color: cs.onSurface.withOpacity(0.5)),
//                       ),
//                     ])),
//           ]),
//         ),
//         Padding(
//           padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
//           child: Wrap(spacing: 10, runSpacing: 8, children: [
//             _badge(
//                 Icons.access_time_rounded,
//                 '${_fmt(s.startTime)} – ${_fmt(s.endTime)}',
//                 AppColors.secondaryOrange),
//             _badge(
//                 Icons.how_to_reg_rounded,
//                 '${_records.isNotEmpty ? _records.where((r) => r.isPresent).length : s.totalAttendees ?? 0} Present',
//                 AppColors.accentGreen),
//           ]),
//         ),
//         const Divider(height: 1),
//         Padding(
//           padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
//           child: Row(
//             mainAxisAlignment: MainAxisAlignment.spaceBetween,
//             children: [
//               Text('Attendance Records',
//                   style: TextStyle(
//                       fontSize: isSmall ? 13 : 15,
//                       fontWeight: FontWeight.bold,
//                       color: cs.onSurface)),
//               ElevatedButton.icon(
//                 onPressed: _isLoading ? null : _generateReport,
//                 icon: const Icon(Icons.file_download_rounded, size: 15),
//                 label: Text(isSmall ? 'Report' : 'Generate Report'),
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: AppColors.primaryBlue,
//                   foregroundColor: Colors.white,
//                   padding: EdgeInsets.symmetric(
//                       horizontal: isSmall ? 10 : 14, vertical: 8),
//                   shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(10)),
//                   textStyle: TextStyle(
//                       fontSize: isSmall ? 11 : 13, fontWeight: FontWeight.w600),
//                   elevation: 0,
//                 ),
//               ),
//             ],
//           ),
//         ),
//         Expanded(child: _buildRecords(isDark, cs, isSmall)),
//       ],
//     );
//   }
//
//   Widget _buildRecords(bool isDark, ColorScheme cs, bool isSmall) {
//     if (_isLoading) {
//       return Center(
//           child: CircularProgressIndicator(
//               color: AppColors.primaryBlue, strokeWidth: 2.5));
//     }
//     if (_error != null) {
//       return Center(
//           child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
//             const Icon(Icons.error_outline, color: Colors.red, size: 40),
//             const SizedBox(height: 12),
//             Text('Failed to load records',
//                 style: TextStyle(color: Colors.red[400])),
//             const SizedBox(height: 12),
//             TextButton(onPressed: _load, child: const Text('Retry')),
//           ]));
//     }
//     if (_records.isEmpty) {
//       return Center(
//           child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
//             Icon(Icons.person_off_rounded, size: 48, color: Colors.grey[400]),
//             const SizedBox(height: 12),
//             Text('No attendance records',
//                 style: TextStyle(fontSize: 15, color: Colors.grey[500])),
//             const SizedBox(height: 4),
//             Text('No students scanned during this session.',
//                 style: TextStyle(fontSize: 12, color: Colors.grey[400])),
//           ]));
//     }
//     return ListView.separated(
//       controller: widget.scrollController,
//       padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
//       itemCount: _records.length,
//       separatorBuilder: (_, __) => const SizedBox(height: 8),
//       itemBuilder: (_, i) => _recordTile(_records[i], i, isDark, cs, isSmall),
//     );
//   }
//
//   Widget _badge(IconData icon, String label, Color color) => Container(
//     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
//     decoration: BoxDecoration(
//       color: color.withOpacity(0.1),
//       borderRadius: BorderRadius.circular(10),
//       border: Border.all(color: color.withOpacity(0.3)),
//     ),
//     child: Row(mainAxisSize: MainAxisSize.min, children: [
//       Icon(icon, size: 14, color: color),
//       const SizedBox(width: 6),
//       Text(label,
//           style: TextStyle(
//               fontSize: 12, fontWeight: FontWeight.w600, color: color)),
//     ]),
//   );
//
//   Widget _recordTile(
//       AttendanceRecord r, int i, bool isDark, ColorScheme cs, bool isSmall) {
//     return Container(
//       padding: EdgeInsets.symmetric(
//           horizontal: isSmall ? 12 : 14, vertical: isSmall ? 10 : 12),
//       decoration: BoxDecoration(
//         color:
//         isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF7F9FF),
//         borderRadius: BorderRadius.circular(12),
//         border: Border.all(
//             color: r.isPresent
//                 ? AppColors.accentGreen.withOpacity(0.2)
//                 : Colors.red.withOpacity(0.15)),
//       ),
//       child: Row(children: [
//         CircleAvatar(
//           radius: isSmall ? 16 : 19,
//           backgroundColor: AppColors.primaryBlue.withOpacity(0.1),
//           child: Text('${i + 1}',
//               style: TextStyle(
//                   fontSize: isSmall ? 11 : 13,
//                   fontWeight: FontWeight.bold,
//                   color: AppColors.primaryBlue)),
//         ),
//         const SizedBox(width: 12),
//         Expanded(
//             child:
//             Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
//               Text(r.studentName,
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: TextStyle(
//                       fontWeight: FontWeight.bold, fontSize: isSmall ? 13 : 14)),
//               const SizedBox(height: 2),
//               Text(
//                   '${r.studentCode}  •  ${DateFormat('h:mm a').format(r.scanTime)}',
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: TextStyle(
//                       fontSize: isSmall ? 11 : 12,
//                       color: cs.onSurface.withOpacity(0.5))),
//             ])),
//         Container(
//           padding:
//           EdgeInsets.symmetric(horizontal: isSmall ? 8 : 10, vertical: 5),
//           decoration: BoxDecoration(
//             color: r.isPresent
//                 ? AppColors.accentGreen.withOpacity(0.12)
//                 : Colors.red.withOpacity(0.1),
//             borderRadius: BorderRadius.circular(8),
//           ),
//           child: Row(mainAxisSize: MainAxisSize.min, children: [
//             Icon(
//               r.isPresent ? Icons.check_circle_rounded : Icons.cancel_rounded,
//               size: isSmall ? 12 : 14,
//               color: r.isPresent ? AppColors.accentGreen : Colors.red,
//             ),
//             const SizedBox(width: 4),
//             Text(r.isPresent ? 'Present' : 'Absent',
//                 style: TextStyle(
//                     fontSize: isSmall ? 10 : 11,
//                     fontWeight: FontWeight.w700,
//                     color: r.isPresent ? AppColors.accentGreen : Colors.red)),
//           ]),
//         ),
//       ]),
//     );
//   }
//
//   String _fmt(String t) {
//     if (t.isEmpty) return '--';
//     try {
//       final p = t.split(':');
//       final h = int.parse(p[0]);
//       final m = p.length > 1 ? int.parse(p[1]) : 0;
//       final hr = h % 12 == 0 ? 12 : h % 12;
//       return '$hr:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
//     } catch (_) {
//       return t;
//     }
//   }
// }