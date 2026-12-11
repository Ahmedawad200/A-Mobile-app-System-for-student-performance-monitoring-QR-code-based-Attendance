// import 'package:flutter/cupertino.dart';
// import 'package:flutter/material.dart';
//
// import 'PastSession.dart';
// import 'PastSessionsDataSource.dart';
//
// class _DetailSheet extends StatelessWidget {
//   final PastSession session;
//   final PastSessionsDataSource dataSource;
//   final String facultyName;
//
//   const _DetailSheet({
//     required this.session,
//     required this.dataSource,
//     required this.facultyName,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     final isDark = Theme.of(context).brightness == Brightness.dark;
//     final cs = Theme.of(context).colorScheme;
//
//     return DraggableScrollableSheet(
//       initialChildSize: 0.75,
//       minChildSize: 0.4,
//       maxChildSize: 0.95,
//       builder: (_, ctrl) => Container(
//         decoration: BoxDecoration(
//           color: isDark ? cs.surface : Colors.white,
//           borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
//         ),
//         child: _DetailContent(
//           session: session,
//           dataSource: dataSource,
//           facultyName: facultyName,
//           isDialog: false,
//           scrollController: ctrl,
//         ),
//       ),
//     );
//   }
// }
