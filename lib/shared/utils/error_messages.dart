/// User-facing error messages. Keeps messages professional and privacy-safe.
/// Never expose raw exceptions, paths, IDs, or internal details to the user.
class ErrorMessages {
  ErrorMessages._();

  /// Generic message when we must not expose any internal error.
  static const String generic =
      'Something went wrong. Please try again.';

  /// Failed to load data (e.g. dashboard, GPA, profile).
  static const String loadFailed =
      'We couldn\'t load the data. Please check your connection and try again.';

  /// Network / connectivity.
  static const String noConnection =
      'No internet connection. Please check your network and try again.';

  /// Timeout.
  static const String timeout =
      'The request took too long. Please try again.';

  /// Server or backend issue (without revealing details).
  static const String serverError =
      'We\'re having trouble reaching the server. Please try again later.';

  // ── GPA calculator validation ──
  static const String courseNameRequired =
      'Course name is required. Please enter or select a course.';
  static const String allFieldsRequired =
      'All fields are required. Please fill in course name, credits, and grade.';
  static const String selectCourseFromList =
      'Please select a course from the list or enter a valid course name.';
  static const String creditsRequired =
      'Please select credit hours (3 or 6) for this course.';
  static const String gradeRequired =
      'Please select a grade for this course.';
  static const String courseSaved =
      'Course saved successfully.';
  static const String semesterSaved =
      'Semester added successfully.';
  static const String courseDeleted =
      'Course removed.';
  static const String semesterDeleted =
      'Semester and all its courses have been removed.';

  /// Converts a raw error (e.g. from exception) into a safe, professional
  /// message for the user. Never returns internal details (paths, IDs, stack).
  static String toUserMessage(String? raw) {
    if (raw == null || raw.trim().isEmpty) return generic;
    final lower = raw.toLowerCase();

    // Known safe, user-helpful patterns → friendly message
    if (lower.contains('socket') || lower.contains('connection') ||
        lower.contains('network') || lower.contains('internet') ||
        lower.contains('failed host lookup')) {
      return noConnection;
    }
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return timeout;
    }
    if (lower.contains('500') || lower.contains('502') || lower.contains('503') ||
        lower.contains('server error') || lower.contains('internal server')) {
      return serverError;
    }
    if (lower.contains('not found') || lower.contains('404')) {
      return 'The requested item was not found.';
    }
    if (lower.contains('unauthorized') || lower.contains('401') ||
        lower.contains('permission denied')) {
      return 'You don\'t have permission to do this.';
    }

    // Never show raw message; it may contain paths, IDs, SQL, etc.
    return generic;
  }

  /// Returns true if the error is network/connectivity related.
  /// [rawOrMessage] can be either raw exception text or already-converted message.
  static bool isNetworkError(String? rawOrMessage) {
    if (rawOrMessage == null || rawOrMessage.trim().isEmpty) return false;
    final msg = rawOrMessage.toLowerCase();
    return msg.contains('internet') ||
        msg.contains('connection') ||
        msg.contains('network') ||
        msg == noConnection.toLowerCase() ||
        toUserMessage(rawOrMessage) == noConnection;
  }

  /// Offline-specific title when network error detected (error screens).
  static const String offlineTitle = 'No internet connection';

  /// Offline-specific subtitle: connect to load [content].
  static String offlineSubtitle(String content) =>
      'Reconnect to refresh $content.';

  /// Offline empty-state title (consistent across Teacher screens, same as Record page).
  static const String offlineEmptyTitle = 'You\'re offline';

  /// Subtitle when offline and no cached data for [content]. Professional, no internal details.
  static String offlineEmptySubtitle(String content) =>
      'Reconnect to view $content. Your last saved data will load when connection is available.';

  // ── Teacher app: offline mode (unified like Record / Attendance History page) ──

  /// Main offline badge/banner title (dashboard, live attendance, dialogs).
  static const String offlineBannerTitle = 'Offline';

  /// Dashboard: when offline, sessions can still run and sync later.
  static const String offlineBannerDescription =
      'You can start and run sessions. Data will sync automatically when you\'re back online.';

  /// Single cached-data banner message for all Teacher screens (records, statistics, students, notifications, etc.).
  /// Keeps wording consistent and avoids exposing implementation details.
  static const String showingCachedData =
      'Showing saved data. Reconnect to get the latest.';

  /// For Students list only: same idea as [showingCachedData], screen-specific.
  static const String showingCachedStudents = showingCachedData;

  /// When offline and no cached data is available for this screen.
  static const String noCachedData =
      'No saved data for this screen. Reconnect to load.';

  /// When showing cached data that may be outdated (e.g. account/privacy).
  static const String cachedDataMayBeOutdated =
      'Showing saved data. It may be outdated. Reconnect to refresh.';

  /// Short line under cached banner: where data is stored (secure, no paths).
  static const String cacheStoredOnDevice = 'Stored on this device';

  /// When viewing cached students and grades need to be submitted.
  static const String connectToSubmitGrades =
      'Reconnect to submit grades.';

  /// Offline session note in Start Session dialog (professional, no technical jargon).
  static const String offlineSessionSyncNote =
      'Session will be saved on this device and synced when you\'re back online.';

  /// When ending a session while offline (snackbar/subtitle).
  static const String offlineSessionEndedMessage =
      'Session ended. Attendance is saved and will sync when you\'re back online.';

  /// When ending a session while online.
  static const String sessionEndedMessage =
      'Session ended. Attendance recording stopped.';

  /// Label for retry button on offline/error screens (consistent across Teacher).
  static const String tryAgain = 'Try again';

  /// Generic error title when something went wrong (not network).
  static const String somethingWentWrong = 'Something went wrong';
}
