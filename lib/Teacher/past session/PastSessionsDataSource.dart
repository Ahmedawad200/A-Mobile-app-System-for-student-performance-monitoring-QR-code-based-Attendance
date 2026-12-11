// import 'package:intl/intl.dart';
// import 'package:supabase_flutter/supabase_flutter.dart';
//
// import '../../generate code offline/offline_live_attendance_cubit.dart';
// import 'PastSession.dart';
//
// class PastSessionsDataSource {
//   final supabase = Supabase.instance.client;
//
//   Future<List<PastSession>> getPastSessions(
//       String facultyId, String role) async {
//     final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
//     try {
//       if (role == 'faculty') {
//         final response = await supabase
//             .from('lectureinstance')
//             .select('''
//               linstanceid, meetingdate, starttime, endtime,
//               lecturecourseoffering!inner(
//                 coursecode, facultysnn,
//                 course:coursecode(coursename)
//               )
//             ''')
//             .eq('lecturecourseoffering.facultysnn', facultyId)
//             .lt('meetingdate', todayStr)
//             .order('meetingdate', ascending: false)
//             .limit(60);
//
//         final sessions = <PastSession>[];
//         for (final e in (response as List<dynamic>)) {
//           final offering = e['lecturecourseoffering'];
//           final count = await supabase
//               .from('lectureattendance')
//               .select('studentid')
//               .eq('linstanceid', e['linstanceid']);
//           sessions.add(PastSession(
//             instanceId: e['linstanceid'].toString(),
//             courseTitle: offering['course']?['coursename'] ?? '',
//             courseCode: offering['coursecode'] ?? '',
//             meetingDate: DateTime.parse(e['meetingdate'].toString()),
//             startTime: e['starttime']?.toString() ?? '',
//             endTime: e['endtime']?.toString() ?? '',
//             sessionType: 'lecture',
//             totalAttendees: (count as List).length,
//           ));
//         }
//         return sessions;
//       } else {
//         final sectionTAs = await supabase
//             .from('sectionta')
//             .select('sectionofferingid')
//             .eq('tasnn', facultyId);
//         if ((sectionTAs as List).isEmpty) return [];
//         final sectionIds =
//         sectionTAs.map((e) => e['sectionofferingid']).toList();
//
//         final response = await supabase
//             .from('sectioninstance')
//             .select('''
//               sinstanceid, meetingdate, starttime, endtime,
//               sectioncourseoffering!fk_sectioninstance_offering(
//                 coursecode, groupnumber,
//                 course:coursecode(coursename)
//               )
//             ''')
//             .inFilter('sectionofferingid', sectionIds)
//             .lt('meetingdate', todayStr)
//             .order('meetingdate', ascending: false)
//             .limit(60);
//
//         final sessions = <PastSession>[];
//         for (final e in (response as List<dynamic>)) {
//           final offering = e['sectioncourseoffering'];
//           final count = await supabase
//               .from('sectionattendance')
//               .select('studentid')
//               .eq('sinstanceid', e['sinstanceid']);
//           sessions.add(PastSession(
//             instanceId: e['sinstanceid'].toString(),
//             courseTitle: offering['course']?['coursename'] ??
//                 'Section ${offering['groupnumber']}',
//             courseCode: offering['coursecode'] ?? '',
//             meetingDate: DateTime.parse(e['meetingdate'].toString()),
//             startTime: e['starttime']?.toString() ?? '',
//             endTime: e['endtime']?.toString() ?? '',
//             sessionType: 'section',
//             totalAttendees: (count as List).length,
//           ));
//         }
//         return sessions;
//       }
//     } catch (e) {
//       if (kDebugMode) debugPrint('  Error fetching past sessions: $e');
//       rethrow;
//     }
//   }
//
//   Future<List<AttendanceRecord>> getAttendanceForSession(
//       String instanceId, String sessionType) async {
//     try {
//       final table =
//       sessionType == 'lecture' ? 'lectureattendance' : 'sectionattendance';
//       final col = sessionType == 'lecture' ? 'linstanceid' : 'sinstanceid';
//       final response = await supabase
//           .from(table)
//           .select(
//           'studentid, scannedat, ispresent, student:studentid(fullname, studentid)')
//           .eq(col, instanceId)
//           .order('scannedat', ascending: true);
//
//       return (response as List<dynamic>).map((json) {
//         final s = json['student'];
//         return AttendanceRecord(
//           studentId: json['studentid'] ?? '',
//           studentName: s?['fullname'] ?? 'Unknown',
//           studentCode: s?['studentid'] ?? json['studentid'] ?? '',
//           scanTime: DateTime.parse(
//               json['scannedat'] ?? DateTime.now().toIso8601String()),
//           isPresent: json['ispresent'] == true,
//         );
//       }).toList();
//     } catch (e) {
//       if (kDebugMode) debugPrint('  Error fetching attendance: $e');
//       rethrow;
//     }
//   }
// }