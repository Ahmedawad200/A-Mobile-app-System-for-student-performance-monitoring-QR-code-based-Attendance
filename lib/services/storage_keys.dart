/// Central definition of all storage keys used across the app.
/// Use these constants to avoid typos and to keep storage consistent.
/// Keys match existing persisted values so upgrades do not lose data.
///
/// ——— Where is the cache? (Teacher app) ———
/// • Account (Privacy): SecureStorage key `account_info_cache_$userId` (see Privacy security.dart).
/// • Notifications: [notifCache(userId)] in AppStorageService (SharedPreferences).
/// • Students list: [teacherAllStudents(facultyId)] in TeacherOfflineCache (AppStorageService).
/// • Statistics: [teacherStats(facultyId)] in TeacherOfflineCache.
/// • Attendance history: [teacherAttendanceHistory(facultyId)] in TeacherOfflineCache.
/// • Past sessions list: [teacherSessions(facultyId)] in TeacherOfflineCache.
abstract final class StorageKeys {
  StorageKeys._();

  // ——— Theme & UI ———
  static const String themeMode = 'theme_mode';

  // ——— Onboarding ———
  static const String hasSeenOnboarding = 'hasSeenOnboarding';

  // ——— Auth & Session (sensitive — use secure storage) ———
  static const String isLoggedIn = 'isLoggedIn';
  static const String userEmail = 'userEmail';
  static const String userRole = 'userRole';
  static const String userId = 'userId';
  static const String userName = 'userName';
  static const String studentId = 'studentId';
  static const String facultyId = 'facultyId';
  static const String taId = 'taId';

  // ——— Remember Me (per role) ———
  static const String rememberMeStudent = 'rememberMe_student';
  static const String rememberMeFaculty = 'rememberMe_faculty';
  static const String rememberMeTA = 'rememberMe_ta';
  static const String rememberedIdStudent = 'rememberedId_student';
  static const String rememberedIdFaculty = 'rememberedId_faculty';
  static const String rememberedIdTA = 'rememberedId_ta';
  static const String rememberedPasswordStudent = 'rememberedPassword_student';
  static const String rememberedPasswordFaculty = 'rememberedPassword_faculty';
  static const String rememberedPasswordTA = 'rememberedPassword_ta';

  // ——— Offline credentials (sensitive — secure storage only) ———
  static const String offlinePasswordStudent = 'offlinePassword_student';
  static const String offlinePasswordFaculty = 'offlinePassword_faculty';
  static const String offlinePasswordTA = 'offlinePassword_ta';
  static const String offlineUserIdStudent = 'offlineUserId_student';
  static const String offlineUserIdFaculty = 'offlineUserId_faculty';
  static const String offlineUserIdTA = 'offlineUserId_ta';
  static const String offlineEmailStudent = 'offlineEmail_student';
  static const String offlineEmailFaculty = 'offlineEmail_faculty';
  static const String offlineEmailTA = 'offlineEmail_ta';
  static const String offlineNameStudent = 'offlineName_student';
  static const String offlineNameFaculty = 'offlineName_faculty';
  static const String offlineNameTA = 'offlineName_ta';

  // ——— Notifications (Notification screen cache) ———
  static const String notifReadIds = 'notif_read_ids';
  static String notifCache(String userId) => 'notifications_cache_$userId';

  // ——— Teacher offline cache (where data is cached per screen) ———
  // Students screen: teacherAllStudents(facultyId)
  // Statistics screen: teacherStats(facultyId)
  // Notification screen: notifCache(userId), notifReadIds
  // Privacy/Account screen: account_info_cache_$userId (SecureStorage, see Privacy security.dart)
  static String teacherCourses(String facultyId) => 'teacher_courses_$facultyId';
  static String teacherSessions(String facultyId) => 'teacher_sessions_$facultyId';
  static String teacherStats(String facultyId) => 'teacher_stats_$facultyId';
  /// Per-course statistics (weekly attendance, grades, at-risk) for offline.
  static String teacherStatsCourse(String facultyId, String offeringId) =>
      'teacher_stats_course_${facultyId}_$offeringId';
  static String teacherStudents(String offeringId) => 'teacher_students_$offeringId';
  static String teacherAllStudents(String facultyId) => 'teacher_all_students_$facultyId';
  static String teacherAttendanceHistory(String facultyId) => 'teacher_attendance_history_$facultyId';

  // ——— Student dashboard customization ———
  static String studentDashboardTemplate(String studentId) =>
      'student_dashboard_template_$studentId';

  // ——— Dashboard cache (per user: faculty and teacher_assistant each have own cache) ———
  static String cachedTodayCoursesForUser(String facultyId) => 'cached_today_courses_$facultyId';
  static String cachedActiveSessionsForUser(String facultyId) => 'cached_active_sessions_$facultyId';
  static String cachedTotalStudentsForUser(String facultyId) => 'cached_total_students_$facultyId';
  static String cachedProfileImageForUser(String facultyId) => 'cached_profile_image_$facultyId';
  static String cacheLastUpdateForUser(String facultyId) => 'cache_last_update_$facultyId';

  // ——— Face verification (per student, valid one semester) ———
  static String faceTemplateRegistered(String studentId) =>
      'face_template_registered_$studentId';
  static String faceTemplateSemester(String studentId) =>
      'face_template_semester_$studentId';

  // ——— Encrypted local DB keys (stored in secure storage) ———
  static const String dbKeyGradesOffline = 'db_key_grades_offline';
  static const String dbKeyAttendanceOffline = 'db_key_attendance_offline';
  static const String dbKeyOfflineSession = 'db_key_offline_session';
  static const String dbKeyGeneralLocal = 'db_key_general_local';
  static const String lastSensitiveAuthAt = 'last_sensitive_auth_at';
}

/// Returns current academic semester code (e.g. F2024, S2025).
/// F = Fall (Sep–Jan), S = Spring (Feb–Jun). Used for face template validity.
String getCurrentAcademicSemester() {
  final now = DateTime.now();
  final month = now.month;
  final year = now.year;
  // Fall: Sep(9)–Jan(1) → F + year (Jan uses previous calendar year for Fall)
  if (month >= 9) return 'F$year'; // Sep–Dec
  if (month <= 1) return 'F${year - 1}'; // Jan = Fall of previous academic year
  return 'S$year'; // Feb–Jun = Spring
}
