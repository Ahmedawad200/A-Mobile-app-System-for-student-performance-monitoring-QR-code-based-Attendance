import 'package:flutter/foundation.dart';

import '../controllers.dart';

class LoginScreen {
  final LoginController _loginController = LoginController();

  String _email = '';
  String _password = '';
  void open() {
    if (kDebugMode) debugPrint('LoginScreen: Opening login screen');
    _displayUI();
  }

  void enterCredentials(String email, String password) {
    if (kDebugMode) {
      debugPrint('LoginScreen: User entering credentials');
      debugPrint('Email: $email');
    }

    // Store credentials temporarily
    _email = email;
    _password = password;

    // Enable login button
    _enableLoginButton();
  }

  void validLogin() {
    if (kDebugMode) debugPrint('LoginScreen: Validating login...');

    // 1. Check if credentials are entered
    if (_email.isEmpty || _password.isEmpty) {
      _showError('Please enter email and password');
      return;
    }

    // 2. Validate using LoginController
    bool isValid = _loginController.checkValidation(_email, _password);

    if (isValid) {
      // 3. Get user data
      Map<String, dynamic> result = _loginController.result(_email);

      // 4. Store user session
      _storeUserSession(result['user']);

      // 5. Navigate to appropriate screen based on role
      _navigateBasedOnRole(result['role']);

      if (kDebugMode) debugPrint('Login successful! Navigating to ${result['role']} screen');
    } else {
      _showError('Invalid email or password');
    }
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying login form with email and password fields');
  }

  void _enableLoginButton() {
    if (kDebugMode) debugPrint('Login button enabled');
  }

  void _showError(String message) {
    if (kDebugMode) debugPrint('Error: $message');
  }

  void _storeUserSession(Map<String, dynamic> userData) {
    if (kDebugMode) debugPrint('Storing user session: ${userData['email']}');
  }

  void _navigateBasedOnRole(String role) {
    switch (role.toLowerCase()) {
      case 'student':
        // Navigate to QR Code Scan Screen
        QRCodeScanScreen().open();
        break;
      case 'faculty':
        // Navigate to Faculty Screen
        FacultyScreen().open();
        break;
      case 'teacherassistant':
        // Navigate to QR Code Generator Screen
        QRCodeGeneratorScreen().open();
        break;
      case 'admin':
        // Navigate to Admin Screen
        AdminScreen().open();
        break;
    }
  }
}

class SearchScreen {
  final CourseController _courseController = CourseController();

  void open() {
    if (kDebugMode) debugPrint('SearchScreen: Opening search screen');
    _displayUI();
  }

  void enterCourseName(String name) {
    if (kDebugMode) debugPrint('SearchScreen: User searching for course: $name');

    // Store search query
    _searchQuery = name;

    // Auto-search as user types (optional)
    if (name.length >= 3) {
      _performSearch();
    }
  }

  void displayResults(List<Map<String, dynamic>> results) {
    if (kDebugMode) debugPrint('SearchScreen: Displaying ${results.length} search results');

    if (results.isEmpty) {
      _showNoResults();
    } else {
      _renderResults(results);
    }
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying search screen with search input field');
  }

  void _performSearch() {
    if (kDebugMode) debugPrint('Performing search for: $_searchQuery');

    // 1. Send query to controller
    List<Map<String, dynamic>> rawResults =
        _courseController.sendSearchQuery(_searchQuery);

    // 2. Get formatted matches
    List<Map<String, dynamic>> results =
        _courseController.returnMatches(rawResults);

    // 3. Display results
    displayResults(results);
  }

  void _showNoResults() {
    if (kDebugMode) debugPrint('No courses found matching: $_searchQuery');
  }

  void _renderResults(List<Map<String, dynamic>> results) {
    if (kDebugMode) debugPrint('Rendering results:');
    for (var result in results) {
      if (kDebugMode) debugPrint('- ${result['courseName']} (${result['courseCode']})');
    }
  }

  String _searchQuery = '';
}

class ManagerScreen {
  final EvaluationSheetController _evaluationController =
      EvaluationSheetController();

  /// Opens the manager screen
  void open() {
    if (kDebugMode) debugPrint('ManagerScreen: Opening report manager screen');
    _displayUI();
  }

  /// Selects export reports option
  void selectExportReports() {
    if (kDebugMode) debugPrint('ManagerScreen: User selected export reports');
    _showReportOptions();
  }

  /// Submits export format selection
  void exportFormatSubmit(String format, String reportType) {
    if (kDebugMode) debugPrint('ManagerScreen: Exporting report as $format');
    if (kDebugMode) debugPrint('Report type: $reportType');

    // 1. Validate format
    if (!_validateFormat(format)) {
      _showError('Invalid export format');
      return;
    }

    // 2. Get current user data
    String studentId = _getSelectedStudent();
    String courseCode = _getSelectedCourse();

    // 3. Request export
    bool success =
        _evaluationController.exportRequest(studentId, courseCode, format);

    if (success) {
      // 4. Get report data
      Map<String, dynamic> reportData = _prepareReportData();
      Map<String, dynamic> result =
          _evaluationController.returnResult(reportData);

      // 5. Trigger download
      _downloadReport(result, format);

      if (kDebugMode) debugPrint('Export successful!');
    } else {
      _showError('Export failed');
    }
  }

  /// Prepares report data for export
  void reportData(Map<String, dynamic> data) {
    if (kDebugMode) debugPrint('ManagerScreen: Processing report data');
    _reportData = data;
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying manager screen with export options');
  }

  void _showReportOptions() {
    if (kDebugMode) debugPrint('Available reports:');
    if (kDebugMode) debugPrint('- Student Attendance Report');
    if (kDebugMode) debugPrint('- Grade Report');
    if (kDebugMode) debugPrint('- Course Summary');
  }

  bool _validateFormat(String format) {
    List<String> validFormats = ['pdf', 'excel', 'csv'];
    return validFormats.contains(format.toLowerCase());
  }

  String _getSelectedStudent() {
    return 'STU_123'; // From UI selection
  }

  String _getSelectedCourse() {
    return 'CS101'; // From UI selection
  }

  Map<String, dynamic> _prepareReportData() {
    return _reportData ?? {};
  }

  void _downloadReport(Map<String, dynamic> data, String format) {
    if (kDebugMode) debugPrint('Downloading report in $format format...');
    String filename = 'report_${DateTime.now().millisecondsSinceEpoch}.$format';
    if (kDebugMode) debugPrint('File saved: $filename');
  }

  void _showError(String message) {
    if (kDebugMode) debugPrint('Error: $message');
  }

  Map<String, dynamic>? _reportData;
}

class FacultyScreen {
  void open() {
    if (kDebugMode) debugPrint('FacultyScreen: Opening faculty dashboard');
    _displayUI();
  }

  void selectExportReports() {
    if (kDebugMode) debugPrint('FacultyScreen: Faculty selected export reports');
    _showReportTypes();
  }

  void exportFormatSubmit(String format) {
    if (kDebugMode) debugPrint('FacultyScreen: Exporting in format: $format');

    // Delegate to ManagerScreen logic or EvaluationSheetController
    ManagerScreen manager = ManagerScreen();
    manager.exportFormatSubmit(format, 'attendance');
  }

  void reportData(Map<String, dynamic> data) {
    if (kDebugMode) debugPrint('FacultyScreen: Report data prepared');
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying faculty dashboard');
    if (kDebugMode) debugPrint('Options: Export Reports, Show Lecture QR Code, View Attendance');
  }

  void _showReportTypes() {
    if (kDebugMode) debugPrint('Report types:');
    if (kDebugMode) debugPrint('1. Attendance Report');
    if (kDebugMode) debugPrint('2. Grades Report');
    if (kDebugMode) debugPrint('3. Student Performance');
  }
}

class QRCodeGeneratorScreen {
  final LectureInstanceController _lectureController =
      LectureInstanceController();
  final SectionInstanceController _sectionController =
      SectionInstanceController();

  void open() {
    if (kDebugMode) debugPrint('QRCodeGeneratorScreen: Opening QR generator');
    _displayUI();
  }

  /// Sets expiry time for QR code
  void setExpiryTime(int minutes) {
    if (kDebugMode) debugPrint('QRCodeGeneratorScreen: Setting expiry time to $minutes minutes');
    _expiryMinutes = minutes;
  }

  /// Generates QR code
  void generateQRCode(String instanceId, String type) {
    if (kDebugMode) debugPrint('QRCodeGeneratorScreen: Generating QR code');
    if (kDebugMode) debugPrint('Instance: $instanceId, Type: $type');

    String qrCode = '';

    if (type.toLowerCase() == 'lecture') {
      // Generate lecture QR code
      qrCode = _lectureController.lectureQRCodeGenerate(instanceId);
    } else if (type.toLowerCase() == 'section') {
      // Generate section QR code
      qrCode = _sectionController.sectionQRCodeGenerate(instanceId);
    }

    if (qrCode.isNotEmpty) {
      _displayQRCode(qrCode);
      _startRefreshTimer();
    } else {
      _showError('Failed to generate QR code');
    }
  }

  /// Refreshes QR code timer
  void refreshTimer() {
    if (kDebugMode) debugPrint('QRCodeGeneratorScreen: Refreshing QR code timer');

    // Check if QR code is expired
    if (_isExpired()) {
      if (kDebugMode) debugPrint('QR code expired, generating new one...');
      _regenerateQRCode();
    } else {
      if (kDebugMode) debugPrint('QR code still valid');
      _updateTimerDisplay();
    }
  }

  /// Returns the generated QR code
  String returnQRCode() {
    if (kDebugMode) debugPrint('QRCodeGeneratorScreen: Returning QR code');
    return _currentQRCode;
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying QR generator screen with timer and refresh button');
  }

  void _displayQRCode(String qrCode) {
    if (kDebugMode) debugPrint('Displaying QR code: $qrCode');
    _currentQRCode = qrCode;
  }

  void _startRefreshTimer() {
    if (kDebugMode) debugPrint('Starting refresh timer for $_expiryMinutes minutes');
    _expiryTime = DateTime.now().add(Duration(minutes: _expiryMinutes));
  }

  bool _isExpired() {
    return DateTime.now().isAfter(_expiryTime);
  }

  void _regenerateQRCode() {
    if (kDebugMode) debugPrint('Regenerating QR code...');
    // Re-generate using the same instance ID
    generateQRCode(_currentInstanceId, _currentType);
  }

  void _updateTimerDisplay() {
    Duration remaining = _expiryTime.difference(DateTime.now());
    if (kDebugMode) debugPrint('Time remaining: ${remaining.inMinutes}:${remaining.inSeconds % 60}');
  }

  void _showError(String message) {
    if (kDebugMode) debugPrint('Error: $message');
  }

  int _expiryMinutes = 10;
  String _currentQRCode = '';
  final String _currentInstanceId = '';
  final String _currentType = '';
  DateTime _expiryTime = DateTime.now();
}

class QRCodeScanScreen {
  final StudentController _studentController = StudentController();

  /// Opens the QR code scan screen
  void open() {
    if (kDebugMode) debugPrint('QRCodeScanScreen: Opening QR scanner');
    _displayUI();
    _initializeCamera();
  }

  /// Scans QR code from camera
  void scanQRCode() {
    if (kDebugMode) debugPrint('QRCodeScanScreen: Scanning QR code...');

    // 1. Access camera
    _accessCamera();

    // 2. Scan QR code
    String scannedCode = _scanFromCamera();

    if (scannedCode.isNotEmpty) {
      // 3. Process scanned code
      _processScannedCode(scannedCode);
    } else {
      _showError('No QR code detected');
    }
  }

  /// Confirms attendance submission
  void attendanceConfirm(String studentId, String scannedQRCode) {
    if (kDebugMode) debugPrint('QRCodeScanScreen: Confirming attendance for student $studentId');

    // 1. Get QR code data
    Map<String, dynamic> qrData = _studentController.QRCodeData(scannedQRCode);

    // 2. Validate QR code
    if (!qrData['valid']) {
      _showError(qrData['message']);
      return;
    }

    // 3. Submit attendance
    bool success = _studentController.submit(
        studentId, qrData['instanceId'], qrData['type']);

    if (success) {
      _showSuccess('Attendance submitted successfully!');
      _navigateBack();
    } else {
      _showError('Failed to submit attendance');
    }
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying QR scan screen with camera view');
  }

  void _initializeCamera() {
    if (kDebugMode) debugPrint('Initializing camera for QR scanning');
  }

  void _accessCamera() {
    if (kDebugMode) debugPrint('Accessing device camera...');
  }

  String _scanFromCamera() {
    // Simulate QR code scanning
    if (kDebugMode) debugPrint('Scanning QR code from camera feed...');
    return 'QR_LEC_INST_123_${DateTime.now().millisecondsSinceEpoch}';
  }

  void _processScannedCode(String code) {
    if (kDebugMode) debugPrint('Processing scanned QR code: $code');

    // Get current student ID
    String studentId = _getCurrentStudentId();

    // Confirm attendance
    attendanceConfirm(studentId, code);
  }

  String _getCurrentStudentId() {
    // Get from session/storage
    return 'STU_12345';
  }

  void _showSuccess(String message) {
    if (kDebugMode) debugPrint('✓ Success: $message');
  }

  void _showError(String message) {
    if (kDebugMode) debugPrint('✗ Error: $message');
  }

  void _navigateBack() {
    if (kDebugMode) debugPrint('Navigating back to student dashboard');
  }
}

class AdminScreen {
  final UserController _userController = UserController();

  /// Opens the admin screen
  void open() {
    if (kDebugMode) debugPrint('AdminScreen: Opening admin dashboard');
    _displayUI();
  }

  /// Selects option to edit users
  void selectEditUsers() {
    if (kDebugMode) debugPrint('AdminScreen: Admin selected Edit Users');
    _showUserManagementOptions();
  }

  /// Displays users data
  void displayUsersData(List<Map<String, dynamic>> users) {
    if (kDebugMode) debugPrint('AdminScreen: Displaying users data');
    if (kDebugMode) debugPrint('Total users: ${users.length}');

    if (users.isEmpty) {
      _showNoUsers();
    } else {
      _renderUsersTable(users);
    }
  }

  /// Adds new user
  void addNewUser(Map<String, dynamic> userData) {
    if (kDebugMode) debugPrint('AdminScreen: Adding new user');
    if (kDebugMode) debugPrint('User data: $userData');

    // 1. Validate input
    if (!_validateUserInput(userData)) {
      _showError('Invalid user data');
      return;
    }

    // 2. Insert user via controller
    bool success = _userController.insertNewUser(userData);

    // 3. Display result
    Map<String, dynamic> result = _userController.displayResult(
        success, 'Create User', userData['email']);

    _showResult(result);

    if (success) {
      _refreshUsersList();
    }
  }

  /// Updates existing user
  void updateExistingUser(String userId, Map<String, dynamic> updatedData) {
    if (kDebugMode) debugPrint('AdminScreen: Updating user $userId');

    // 1. Update user via controller
    bool success = _userController.editExistingUser(userId, updatedData);

    // 2. Display result
    Map<String, dynamic> result =
        _userController.displayResult(success, 'Update User', userId);

    _showResult(result);

    if (success) {
      _refreshUsersList();
    }
  }

  /// Deletes existing user
  void deleteExistingUser(String userId) {
    if (kDebugMode) debugPrint('AdminScreen: Deleting user $userId');

    // 1. Confirm deletion
    bool confirmed = _confirmDeletion(userId);

    if (!confirmed) {
      if (kDebugMode) debugPrint('Deletion cancelled');
      return;
    }

    // 2. Delete user via controller
    bool success = _userController.removeExistingUser(userId);

    // 3. Display result
    Map<String, dynamic> result =
        _userController.displayResult(success, 'Delete User', userId);

    _showResult(result);

    if (success) {
      _refreshUsersList();
    }
  }

  /// Displays operation result
  void displayResult(Map<String, dynamic> result) {
    if (kDebugMode) debugPrint('AdminScreen: Operation result');
    if (kDebugMode) debugPrint('Success: ${result['success']}');
    if (kDebugMode) debugPrint('Message: ${result['message']}');
  }

  void _displayUI() {
    if (kDebugMode) debugPrint('Displaying admin dashboard');
    if (kDebugMode) debugPrint('Options: Edit Users, Manage Courses, System Settings');
  }

  void _showUserManagementOptions() {
    if (kDebugMode) debugPrint('User Management Options:');
    if (kDebugMode) debugPrint('1. Add New User');
    if (kDebugMode) debugPrint('2. Edit User');
    if (kDebugMode) debugPrint('3. Delete User');
    if (kDebugMode) debugPrint('4. View All Users');

    // Load all users
    List<Map<String, dynamic>> users = _userController.getAllUsersData();
    displayUsersData(users);
  }

  void _showNoUsers() {
    if (kDebugMode) debugPrint('No users found in the system');
  }

  void _renderUsersTable(List<Map<String, dynamic>> users) {
    if (kDebugMode) {
      debugPrint('Users Table:');
    }
    if (kDebugMode) {
      debugPrint('─────────────────────────────────────────');
    }
    for (var user in users) {
      if (kDebugMode) {
        debugPrint(
          'ID: ${user['userId']} | Name: ${user['fullname']} | Role: ${user['role']}');
      }
    }
    if (kDebugMode) {
      debugPrint('─────────────────────────────────────────');
    }
  }

  bool _validateUserInput(Map<String, dynamic> userData) {
    return userData.containsKey('email') &&
        userData.containsKey('fullname') &&
        userData.containsKey('role');
  }

  void _showError(String message) {
    if (kDebugMode) debugPrint('✗ Error: $message');
  }

  void _showResult(Map<String, dynamic> result) {
    if (result['success']) {
      if (kDebugMode) debugPrint('✓ ${result['message']}');
    } else {
      if (kDebugMode) debugPrint('✗ ${result['message']}');
    }
  }

  bool _confirmDeletion(String userId) {
    if (kDebugMode) debugPrint('⚠ Confirm deletion of user: $userId');
    if (kDebugMode) debugPrint('Are you sure? (y/n)');
    // In real app, show confirmation dialog
    return true;
  }

  void _refreshUsersList() {
    if (kDebugMode) debugPrint('Refreshing users list...');
    List<Map<String, dynamic>> users = _userController.getAllUsersData();
    displayUsersData(users);
  }
}

class LoginController {
  bool checkValidation(String email, String password) => true;
  Map<String, dynamic> result(String email) => {
        'user': {'email': email},
        'role': 'Student'
      };
}
