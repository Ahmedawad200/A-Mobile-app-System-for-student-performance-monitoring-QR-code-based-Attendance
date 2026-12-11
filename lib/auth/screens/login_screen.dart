import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:bcrypt/bcrypt.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';
import '../../logger.dart';
import 'forgot_password_screen.dart';
import '../../ustils/supabase_manager.dart';
import '../../services/auth_service.dart';
import '../state/app_auth_state.dart';
import '../../shared/utils/page_transitions.dart';
import '../../shared/widgets/loading_animation.dart';
import '../../shared/widgets/hover_scale_widget.dart';
import '../../shared/widgets/animated_text_field.dart';
import '../../shared/widgets/theme_toggle_button.dart';
import '../../shared/utils/app_colors.dart';
import '../../face recognition_  my version/FaceEmbeddingService.dart';
import '../../face recognition_  my version/polygon_frame_painter.dart';
import 'app_root.dart';

class LoginScreen extends StatefulWidget {
  final String role;
  final String roleName;

  const LoginScreen({
    super.key,
    required this.role,
    required this.roleName,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final LocalAuthentication _localAuth = LocalAuthentication();

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _rememberMe = false;
  bool _biometricAvailable = false;
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  // Step control: 'credentials' → 'biometric' → 'face'
  String _currentStep = 'credentials';

  // Validated login data held between steps
  String? _pendingUserId;
  String? _pendingUserName;
  String? _pendingEmail;
  bool _pendingIsOffline = false;

  // Biometric animation state: idle | scanning | success | error
  String _biometricState = 'idle';

  // ── Face verification state ──────────────────────────────────────────────
  CameraController? _cameraController;
  bool _isCameraReady = false;
  bool _isFaceStreamActive = false;
  bool _isFaceDetecting = false;
  bool _isFaceVerifying = false;
  bool _faceChallengePasssed = false;
  Rect? _trackedFaceRect;
  String _faceStatusMessage = '';
  String _faceChallengeText = '';
  String? _currentFaceChallenge;
  bool _hasFaceEmbedding = false;

  late FaceDetector _faceDetector;
  final FaceEmbeddingService _embeddingService = FaceEmbeddingService();
  List<double>? _savedEmbedding;

  static const List<String> _faceChallenges = [
    'SMILE',
    'BLINK',
    'TURN LEFT',
    'TURN RIGHT',
  ];

  // ── Animation controllers ────────────────────────────────────────────────
  late AnimationController _heroController;
  late AnimationController _sheetController;
  late AnimationController _pulseController;
  late AnimationController _biometricPulseController;
  late AnimationController _biometricRippleController;
  late AnimationController _biometricSuccessController;

  // Hero animations
  late Animation<double> _logoFade;
  late Animation<double> _logoScale;
  late Animation<double> _textFade;
  late Animation<Offset> _textSlide;
  late Animation<double> _pillsFade;

  // Sheet animations
  late Animation<double> _sheetFade;
  late Animation<Offset> _sheetSlide;

  // Pulse ring on logo
  late Animation<double> _pulse;

  // Biometric animations
  late Animation<double> _biometricPulseAnimation;
  late Animation<double> _biometricRipple1Animation;
  late Animation<double> _biometricRipple2Animation;
  late Animation<double> _biometricRipple3Animation;
  late Animation<double> _biometricSuccessAnimation;

  // ── Helpers ──────────────────────────────────────────────────────────────

  String get _idHint {
    if (widget.role == 'student') return 'Enter your Email or ID';
    if (widget.role == 'faculty') return 'Enter your Email or SSN';
    return 'Enter your Email or SSN';
  }

  String get _userTypeForDb {
    if (widget.role == 'teacher_assistant') return 'ta';
    return widget.role;
  }

  String get _biometricLabel {
    if (Platform.isIOS) return 'Face ID / Touch ID';
    return 'Biometric required';
  }

  // ── Lifecycle ────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _loadSavedCredentials();
    _checkBiometricAvailability();
    _initFaceServices();
  }

  Future<void> _initFaceServices() async {
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        minFaceSize: 0.15,
        performanceMode: FaceDetectorMode.fast,
      ),
    );
    await _embeddingService.initialize();
  }

  void _initializeAnimations() {
    // ── Hero / sheet controllers (mirrors WelcomeScreen) ──────────────────
    _heroController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _sheetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    // Hero
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    _logoScale = Tween<double>(begin: 0.75, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
      ),
    );
    _textFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.35, 0.9, curve: Curves.easeOut),
      ),
    );
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.35, 0.9, curve: Curves.easeOutCubic),
      ),
    );
    _pillsFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _heroController,
        curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
      ),
    );

    // Sheet
    _sheetFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _sheetController, curve: Curves.easeOut),
    );
    _sheetSlide = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _sheetController, curve: Curves.easeOutCubic),
    );

    // Pulse
    _pulse = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // ── Biometric controllers ─────────────────────────────────────────────
    _biometricPulseController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    )..repeat(reverse: true);
    _biometricRippleController = AnimationController(
      duration: const Duration(milliseconds: 350),
      vsync: this,
    );
    _biometricSuccessController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _biometricPulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(
          parent: _biometricPulseController, curve: Curves.easeInOut),
    );
    _biometricRipple1Animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _biometricRippleController,
          curve: const Interval(0.0, 0.7, curve: Curves.easeOut)),
    );
    _biometricRipple2Animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _biometricRippleController,
          curve: const Interval(0.15, 0.85, curve: Curves.easeOut)),
    );
    _biometricRipple3Animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _biometricRippleController,
          curve: const Interval(0.3, 1.0, curve: Curves.easeOut)),
    );
    _biometricSuccessAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 0.92), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.0), weight: 30),
    ]).animate(CurvedAnimation(
        parent: _biometricSuccessController, curve: Curves.easeInOut));

    // Sequence
    _heroController.forward();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _sheetController.forward();
    });
  }

  Future<void> _checkBiometricAvailability() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      final available = await _localAuth.getAvailableBiometrics();
      if (mounted) {
        setState(() {
          _biometricAvailable = canCheck && isSupported && available.isNotEmpty;
        });
      }
    } on PlatformException catch (_) {
      if (mounted) setState(() => _biometricAvailable = false);
    }
  }

  Future<void> _loadSavedCredentials() async {
    final savedId = await AuthService.getRememberedEmail(widget.role);
    final savedPassword = await AuthService.getRememberedPassword(widget.role);
    if (mounted) {
      setState(() {
        if (savedId != null) {
          _idController.text = savedId;
        }
        if (savedPassword != null) {
          _passwordController.text = savedPassword;
        }
        _rememberMe = (savedId != null && savedId.isNotEmpty) ||
            (savedPassword != null && savedPassword.isNotEmpty);
      });
    }
  }

  @override
  void dispose() {
    _heroController.dispose();
    _sheetController.dispose();
    _pulseController.dispose();
    _biometricPulseController.dispose();
    _biometricRippleController.dispose();
    _biometricSuccessController.dispose();
    _scrollController.dispose();
    _idController.dispose();
    _passwordController.dispose();
    _faceDetector.close();
    _embeddingService.dispose();
    _stopFaceStream();
    _cameraController?.dispose();
    super.dispose();
  }

  // ── Network helpers ──────────────────────────────────────────────────────

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('google.com');
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    }
  }

  bool _isNetworkError(dynamic e) {
    final s = e.toString().toLowerCase();
    return s.contains('socket') ||
        s.contains('connection') ||
        s.contains('network') ||
        s.contains('host lookup') ||
        s.contains('failed host') ||
        s.contains('timeout') ||
        s.contains('timed out');
  }

  Future<bool> _tryOfflineLogin(String loginInput, String password) async {
    final isValid = await AuthService.verifyOfflineCredentials(
      userId: loginInput,
      password: password,
      role: widget.role,
    );
    if (!isValid) return false;
    final offlineCreds = await AuthService.getOfflineCredentials(widget.role);
    _pendingUserId = offlineCreds['userId'] ?? '';
    _pendingUserName = offlineCreds['userName'] ?? '';
    _pendingEmail = offlineCreds['email'] ?? '';
    _pendingIsOffline = true;
    return true;
  }

  // ─── STEP 1: Validate credentials ────────────────────────────────────────

  Future<void> _handleCredentialsSubmit() async {
    if (_lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!)) {
      _showError(
        'Too many failed attempts. Try again in '
        '${_lockoutUntil!.difference(DateTime.now()).inMinutes + 1} minutes.',
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      String loginInput = _idController.text.trim();
      if (loginInput.contains('@')) loginInput = loginInput.toLowerCase();
      if (widget.role == 'student' && !loginInput.contains('@')) {
        loginInput = _normalizeStudentIdInput(loginInput);
      }

      final password = _passwordController.text.trim();
      final hasInternet = await _hasInternetConnection();
      bool validated = false;

      if (!hasInternet) {
        validated = await _tryOfflineLogin(loginInput, password);
        if (!validated) {
          final hasAny = await AuthService.hasOfflineCredentials(widget.role);
          throw Exception(
            hasAny
                ? 'Credentials don\'t match. Sign in once online with "Remember Me" to enable offline login.'
                : 'Sign in once while online with "Remember Me" checked to enable offline login.',
          );
        }
      } else {
        try {
          await _validateOnlineCredentials(loginInput, password);
          validated = true;
        } catch (e) {
          if (_isNetworkError(e)) {
            validated = await _tryOfflineLogin(loginInput, password);
          }
          if (!validated) rethrow;
        }
      }

      if (!validated) return;
      _failedAttempts = 0;
      _lockoutUntil = null;

      // Persist offline credentials as soon as Step 1 (email/password) passes
      // online, BEFORE going into the biometric/face step. This guarantees that
      // if the user later goes offline (or the biometric/face step is
      // interrupted), they can still log in locally with "Remember Me".
      if (_rememberMe && !_pendingIsOffline && _pendingUserId != null) {
        try {
          await AuthService.saveRememberedEmail(
              email: _idController.text.trim(), role: widget.role);
          await AuthService.saveRememberedPassword(
            password: _passwordController.text.trim(),
            role: widget.role,
          );
          await AuthService.saveOfflineCredentials(
            userId: _pendingUserId!,
            password: _passwordController.text.trim(),
            email: _pendingEmail ?? '',
            userName: _pendingUserName ?? '',
            role: widget.role,
          );
        } catch (_) {
          // Non-fatal: if persisting fails, we still continue the flow.
        }
      } else if (!_rememberMe && !_pendingIsOffline) {
        // If user unchecked Remember Me, clear any stale offline creds so
        // they can't be mistaken for the current account.
        try {
          await AuthService.clearRememberedEmail(widget.role);
          await AuthService.clearOfflineCredentials(widget.role);
        } catch (_) {}
      }

      setState(() => _isLoading = false);

      if (_pendingUserId != null) {
        _hasFaceEmbedding = await _hasStoredFaceEmbedding();
      }

      if (_biometricAvailable) {
        _goToBiometricStep();
      } else if (_hasFaceEmbedding) {
        await _goToFaceStep();
      } else {
        await _finalizeLogin();
      }
    } catch (e) {
      _failedAttempts += 1;
      if (_failedAttempts >= 5) {
        final lockMins = 1 << (_failedAttempts - 5);
        _lockoutUntil = DateTime.now().add(Duration(minutes: lockMins));
      }
      setState(() => _isLoading = false);
      _showError(_userFriendlyErrorMessage(e.toString()));
    }
  }

  String _userFriendlyErrorMessage(String raw) {
    final msg = raw.replaceAll('Exception: ', '').trim();
    if (msg.isEmpty) return 'Something went wrong. Please try again.';
    final lower = msg.toLowerCase();
    if (lower.contains('json object requested') ||
        lower.contains('multiple (or no) rows returned') ||
        lower.contains('application/vnd.pgrst.object+json requires 1 row') ||
        lower.contains('postgrestexception')) {
      return 'Invalid email/ID or password. Please check and try again.';
    }
    if (msg.contains('Remember Me') || msg.contains('offline login')) {
      return msg;
    }
    if (lower.contains('network') ||
        lower.contains('connection') ||
        lower.contains('socket') ||
        lower.contains('host lookup') ||
        lower.contains('failed host') ||
        lower.contains('no internet')) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (lower.contains('invalid credentials') ||
        lower.contains('incorrect password') ||
        lower.contains('user not found') ||
        lower.contains('invalid email')) {
      return 'Invalid email/ID or password. Please check and try again.';
    }
    return msg;
  }

  Future<Map<String, dynamic>?> _singleOrNullSecure({
    required List<Map<String, dynamic>> rows,
    required String tableName,
    required String lookupValue,
    required String userType,
  }) async {
    if (rows.isEmpty) return null;
    if (rows.length > 1) {
      await SystemLogger.logEvent(
        eventType: 'authentication',
        action: 'duplicate_identity_rows',
        severity: 'warning',
        entityType: userType,
        entityId: lookupValue,
        actorType: userType,
        actorId: lookupValue,
        description: 'Duplicate rows detected during login lookup',
        details: {
          'table': tableName,
          'lookup': lookupValue,
          'row_count': rows.length,
          'timestamp': DateTime.now().toIso8601String(),
        },
      );
      throw Exception('Invalid credentials.');
    }
    return rows.first;
  }

  Future<void> _validateOnlineCredentials(
      String loginInput, String password) async {
    final supabase = SupabaseManager.client;
    final userType = _userTypeForDb;
    final bool isEmail = loginInput.contains('@');
    String userId = loginInput;
    String userEmail = '';

    if (widget.role == 'student') {
      if (isEmail) {
        final sRows = List<Map<String, dynamic>>.from(await supabase
            .from('student')
            .select('studentid, email')
            .eq('email', loginInput)
            .limit(2));
        final s = await _singleOrNullSecure(
          rows: sRows,
          tableName: 'student',
          lookupValue: loginInput,
          userType: userType,
        );
        if (s != null) {
          userId = (s['studentid'] ?? '').toString();
          userEmail = (s['email'] ?? '').toString();
        } else {
          userId = loginInput;
        }
      } else {
        final normalizedId = _normalizeStudentIdInput(loginInput);
        userId = normalizedId;
        final sRows = List<Map<String, dynamic>>.from(await supabase
            .from('student')
            .select('studentid, email')
            .eq('studentid', normalizedId)
            .limit(2));
        final s = await _singleOrNullSecure(
          rows: sRows,
          tableName: 'student',
          lookupValue: normalizedId,
          userType: userType,
        );
        if (s != null) userEmail = (s['email'] ?? '').toString();
      }
    } else {
      if (isEmail) {
        if (widget.role == 'faculty') {
          final fRows = List<Map<String, dynamic>>.from(await supabase
              .from('faculty')
              .select('facultysnn, email')
              .eq('email', loginInput)
              .limit(2));
          final f = await _singleOrNullSecure(
            rows: fRows,
            tableName: 'faculty',
            lookupValue: loginInput,
            userType: userType,
          );
          if (f != null) {
            userId = f['facultysnn'];
            userEmail = f['email'];
          } else {
            userId = loginInput;
          }
        } else {
          final tRows = List<Map<String, dynamic>>.from(await supabase
              .from('ta')
              .select('tasnn, email')
              .eq('email', loginInput)
              .limit(2));
          final t = await _singleOrNullSecure(
            rows: tRows,
            tableName: 'ta',
            lookupValue: loginInput,
            userType: userType,
          );
          if (t != null) {
            userId = t['tasnn'];
            userEmail = t['email'];
          } else {
            userId = loginInput;
          }
        }
      } else {
        userId = loginInput;
      }
    }

    Map<String, dynamic>? creds;

    if (widget.role == 'student' && !isEmail) {
      final normalizedId = _normalizeStudentIdInput(loginInput);
      final withoutLeadingZeros = _normalizeStudentIdInput(
        loginInput,
        keepLeadingZeros: false,
      );
      final candidateIds = <String>{normalizedId, withoutLeadingZeros}
        ..removeWhere((e) => e.trim().isEmpty);
      final exactRows = List<Map<String, dynamic>>.from(await supabase
          .from('user_credentials')
          .select('user_id, user_type, hashed_password')
          .eq('user_type', userType)
          .inFilter('user_id', candidateIds.toList())
          .limit(2));
      creds = await _singleOrNullSecure(
        rows: exactRows,
        tableName: 'user_credentials',
        lookupValue: normalizedId,
        userType: userType,
      );

      if (creds == null) {
        final broadRows = List<Map<String, dynamic>>.from(await supabase
            .from('user_credentials')
            .select('user_id, user_type, hashed_password')
            .eq('user_type', userType)
            .ilike('user_id', '%$withoutLeadingZeros%')
            .limit(10));
        final matchedRows = broadRows.where((row) {
          final stored = (row['user_id'] ?? '').toString();
          return _studentIdMatchesInput(stored, loginInput);
        }).toList();
        creds = await _singleOrNullSecure(
          rows: matchedRows,
          tableName: 'user_credentials',
          lookupValue: loginInput,
          userType: userType,
        );
      }

      if (creds != null && creds['user_id'] != null) {
        userId = creds['user_id'].toString();
      }
    } else {
      final credsRows = List<Map<String, dynamic>>.from(await supabase
          .from('user_credentials')
          .select('user_id, user_type, hashed_password')
          .eq('user_id', userId)
          .eq('user_type', userType)
          .limit(2));
      creds = await _singleOrNullSecure(
        rows: credsRows,
        tableName: 'user_credentials',
        lookupValue: userId,
        userType: userType,
      );
    }

    if (creds == null) {
      await SystemLogger.logFailedLogin(
          userId: userId, userType: userType, reason: 'User not found');
      throw Exception('Invalid credentials.');
    }
    final storedPassword = (creds['hashed_password'] ?? '').toString();
    final bool validPassword = await _verifyPasswordAndUpgradeIfNeeded(
      supabase: supabase,
      userType: userType,
      userId: userId,
      storedPassword: storedPassword,
      enteredPassword: password,
    );
    if (!validPassword) {
      await SystemLogger.logFailedLogin(
          userId: userId, userType: userType, reason: 'Incorrect password');
      throw Exception('Invalid credentials.');
    }

    String fullName = '';
    String entityId = userId;

    if (!isEmail || userEmail.isEmpty) {
      if (widget.role == 'student') {
        final s = await supabase
            .from('student')
            .select('studentid, fullname, email')
            .eq('studentid', userId)
            .maybeSingle();
        if (s == null) throw Exception('Student not found.');
        fullName = s['fullname'];
        entityId = s['studentid'];
        userEmail = s['email'];
      } else if (widget.role == 'faculty') {
        final f = await supabase
            .from('faculty')
            .select('facultysnn, fullname, email')
            .eq('facultysnn', userId)
            .maybeSingle();
        if (f == null) throw Exception('Faculty not found.');
        fullName = f['fullname'];
        entityId = f['facultysnn'];
        userEmail = f['email'];
      } else {
        final t = await supabase
            .from('ta')
            .select('tasnn, fullname, email')
            .eq('tasnn', userId)
            .maybeSingle();
        if (t == null) throw Exception('TA not found.');
        fullName = t['fullname'];
        entityId = t['tasnn'];
        userEmail = t['email'];
      }
    } else {
      if (widget.role == 'student') {
        final s = await supabase
            .from('student')
            .select('fullname')
            .eq('studentid', userId)
            .maybeSingle();
        fullName = s?['fullname'] ?? '';
      } else if (widget.role == 'faculty') {
        final f = await supabase
            .from('faculty')
            .select('fullname')
            .eq('facultysnn', userId)
            .maybeSingle();
        fullName = f?['fullname'] ?? '';
      } else {
        final t = await supabase
            .from('ta')
            .select('fullname')
            .eq('tasnn', userId)
            .maybeSingle();
        fullName = t?['fullname'] ?? '';
      }
    }

    _pendingUserId = entityId;
    _pendingUserName = fullName;
    _pendingEmail = userEmail;
  }

  Future<bool> _verifyPasswordAndUpgradeIfNeeded({
    required dynamic supabase,
    required String userType,
    required String userId,
    required String storedPassword,
    required String enteredPassword,
  }) async {
    try {
      final isBcrypt = storedPassword.startsWith(r'$2a$') ||
          storedPassword.startsWith(r'$2b$') ||
          storedPassword.startsWith(r'$2y$');

      // Preferred path: secure bcrypt verification.
      if (isBcrypt) {
        return BCrypt.checkpw(enteredPassword, storedPassword);
      }

      // Legacy compatibility: some old rows store plain text in hashed_password.
      // Allow once, then transparently upgrade to bcrypt.
      if (storedPassword == enteredPassword) {
        final upgradedHash = BCrypt.hashpw(enteredPassword, BCrypt.gensalt());
        await supabase
            .from('user_credentials')
            .update({'hashed_password': upgradedHash})
            .eq('user_id', userId)
            .eq('user_type', userType);
        return true;
      }

      return false;
    } catch (_) {
      return false;
    }
  }


  String _normalizeStudentIdInput(String raw,
      {bool keepLeadingZeros = true}) {
    final digitsOnly = raw.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.isEmpty) return raw;
    if (keepLeadingZeros) return digitsOnly;
    final normalized = digitsOnly.replaceFirst(RegExp(r'^0+'), '');
    return normalized.isEmpty ? '0' : normalized;
  }

  String _digitsOnly(String raw) => raw.replaceAll(RegExp(r'\D'), '');

  String _normalizeDigitsLoose(String raw) {
    final onlyDigits = _digitsOnly(raw);
    if (onlyDigits.isEmpty) {
      return '';
    }
    final normalized = onlyDigits.replaceFirst(RegExp(r'^0+'), '');
    return normalized.isEmpty ? '0' : normalized;
  }

  List<String> _extractDigitTokens(String raw) {
    return RegExp(r'\d+')
        .allMatches(raw)
        .map((m) => m.group(0) ?? '')
        .where((token) => token.isNotEmpty)
        .toList();
  }

  bool _studentIdMatchesInput(String storedUserId, String loginInputRaw) {
    final inputNormalized = _normalizeDigitsLoose(loginInputRaw);
    if (inputNormalized.isEmpty) {
      return false;
    }

    final storedNormalized = _normalizeDigitsLoose(storedUserId);
    if (storedNormalized == inputNormalized) {
      return true;
    }

    final digitTokens = _extractDigitTokens(storedUserId)
        .map(_normalizeDigitsLoose)
        .where((token) => token.isNotEmpty)
        .toList();
    return digitTokens.contains(inputNormalized);
  }

  // ─── STEP 2: Biometric ───────────────────────────────────────────────────

  void _goToBiometricStep() {
    setState(() {
      _currentStep = 'biometric';
      _biometricState = 'idle';
    });
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted && _currentStep == 'biometric') _triggerBiometric();
    });
  }

  Future<void> _triggerBiometric() async {
    if (_biometricState == 'scanning') return;
    setState(() => _biometricState = 'scanning');
    _biometricRippleController.repeat();
    _biometricPulseController.stop();

    try {
      final authenticated = await _localAuth.authenticate(
        localizedReason: Platform.isIOS
            ? 'Use Face ID or Touch ID to log in securely'
            : 'Use your fingerprint or face to log in securely',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
          useErrorDialogs: true,
          sensitiveTransaction: true,
        ),
      );

      if (!mounted) return;

      if (authenticated) {
        _biometricRippleController.stop();
        setState(() => _biometricState = 'success');
        await _biometricSuccessController.forward(from: 0);
        HapticFeedback.mediumImpact();
        await Future.delayed(const Duration(milliseconds: 150));

        if (_hasFaceEmbedding) {
          await _goToFaceStep();
        } else {
          await _finalizeLogin();
        }
      } else {
        _onBiometricFailed();
      }
    } on PlatformException catch (e) {
      debugPrint('Biometric error: ${e.code} - ${e.message}');
      _onBiometricFailed();
    }
  }

  void _onBiometricFailed() {
    if (!mounted) return;
    _biometricRippleController.stop();
    setState(() => _biometricState = 'error');
    _biometricSuccessController.forward(from: 0);
    HapticFeedback.vibrate();
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted && _currentStep == 'biometric') {
        setState(() => _biometricState = 'idle');
        _biometricSuccessController.reset();
        _biometricPulseController.repeat(reverse: true);
      }
    });
  }

  void _resetBiometricControllers() {
    _biometricRippleController.stop();
    _biometricSuccessController.reset();
    _biometricPulseController.repeat(reverse: true);
  }

  // ─── STEP 3: Face Verification ────────────────────────────────────────────

  Future<void> _goToFaceStep() async {
    _savedEmbedding = await _loadStoredFaceEmbedding();

    if (_savedEmbedding == null) {
      await _finalizeLogin();
      return;
    }

    if (!mounted) return;
    setState(() {
      _currentStep = 'face';
      _faceChallengePasssed = false;
      _isFaceVerifying = false;
      _trackedFaceRect = null;
      _faceStatusMessage = '';
    });

    _assignFaceChallenge();
    await _initFaceCamera();
  }

  void _assignFaceChallenge() {
    _currentFaceChallenge =
    _faceChallenges[DateTime.now().millisecondsSinceEpoch % _faceChallenges.length];
    setState(() {
      _faceChallengeText = _currentFaceChallenge!;
      _faceStatusMessage = _faceInstructionFor(_currentFaceChallenge!);
      _faceChallengePasssed = false;
    });
  }

  String _faceInstructionFor(String challenge) {
    switch (challenge) {
      case 'SMILE':
        return 'Please smile at the camera';
      case 'BLINK':
        return 'Please blink both eyes';
      case 'TURN LEFT':
        return 'Turn your head slightly left';
      case 'TURN RIGHT':
        return 'Turn your head slightly right';
      default:
        return 'Follow the instruction above';
    }
  }

  Future<void> _initFaceCamera() async {
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _cameraController = CameraController(
        front,
        ResolutionPreset.medium,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await _cameraController!.initialize();
      if (mounted) {
        setState(() => _isCameraReady = true);
        _startFaceLiveness();
      }
    } catch (e) {
      debugPrint('[FaceLogin] Camera init error: $e');
      _onFaceVerificationFailed(_mapFaceCameraInitError(e));
    }
  }

  String _mapFaceCameraInitError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('permission') || msg.contains('denied')) {
      return 'Camera permission is required for face verification. Please allow camera access and try again.';
    }
    if (msg.contains('camera') && msg.contains('in use')) {
      return 'Camera is being used by another app. Close other camera apps and try again.';
    }
    if (msg.contains('no cameras')) {
      return 'No camera detected on this device. Face verification cannot continue.';
    }
    return 'Unable to start camera for face verification. Please try again.';
  }

  void _startFaceLiveness() {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized) return;
    if (_isFaceStreamActive) return;
    _isFaceStreamActive = true;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isFaceDetecting || _isFaceVerifying) return;
      _isFaceDetecting = true;

      try {
        final inputImage = _convertFaceCameraImage(image);
        if (inputImage == null) return;

        final faces = await _faceDetector.processImage(inputImage);
        if (!mounted) return;

        if (faces.isNotEmpty) {
          final face = faces.first;
          _updateFaceRect(face);

          bool gesturePassed = false;
          switch (_currentFaceChallenge) {
            case 'SMILE':
              gesturePassed = (face.smilingProbability ?? 0.0) > 0.60;
              break;
            case 'BLINK':
              final l = face.leftEyeOpenProbability ?? 1.0;
              final r = face.rightEyeOpenProbability ?? 1.0;
              gesturePassed = l < 0.45 && r < 0.45;
              break;
            case 'TURN LEFT':
              gesturePassed = (face.headEulerAngleY ?? 0.0) < -12;
              break;
            case 'TURN RIGHT':
              gesturePassed = (face.headEulerAngleY ?? 0.0) > 12;
              break;
          }

          if (gesturePassed && !_isFaceVerifying && mounted) {
            _isFaceVerifying = true;
            await _onFaceLivenessPassed();
          }
        } else {
          if (mounted) setState(() => _trackedFaceRect = null);
        }
      } catch (_) {
      } finally {
        _isFaceDetecting = false;
      }
    });
  }

  void _updateFaceRect(Face face) {
    if (_cameraController == null || !mounted) return;
    final previewSize = _cameraController!.value.previewSize!;
    final screenSize = MediaQuery.of(context).size;
    final double imgW = previewSize.height;
    final double imgH = previewSize.width;
    final double scaleX = screenSize.width / imgW;
    final double scaleY = (screenSize.height * 0.55) / imgH;
    final bb = face.boundingBox;
    setState(() {
      _trackedFaceRect = Rect.fromLTWH(
        bb.left * scaleX,
        bb.top * scaleY,
        bb.width * scaleX,
        bb.height * scaleY,
      );
    });
  }

  Future<void> _onFaceLivenessPassed() async {
    if (mounted) {
      setState(() {
        _faceChallengePasssed = true;
        _faceStatusMessage = 'Verifying identity...';
      });
    }
    await _stopFaceStream();

    try {
      final picture = await _cameraController!.takePicture();
      final imageFile = File(picture.path);

      final liveEmbedding =
      await _embeddingService.extractEmbeddingFromFile(imageFile);

      if (liveEmbedding == null) {
        _onFaceVerificationFailed(
            'No clear face was detected. Center your face in the frame with good lighting, then try again.');
        return;
      }

      final isMatch =
      _embeddingService.isMatch(liveEmbedding, _savedEmbedding!);

      if (isMatch) {
        if (mounted) {
          setState(() => _faceStatusMessage = 'Identity verified! Logging in…');
        }
        HapticFeedback.mediumImpact();
        await Future.delayed(const Duration(milliseconds: 800));
        await _finalizeLogin();
      } else {
        _onFaceVerificationFailed(
            'Face does not match this account. Please use the correct account or verify again clearly.');
      }
    } catch (e) {
      debugPrint('[FaceLogin] Verification error: $e');
      _onFaceVerificationFailed(_mapFaceVerificationRuntimeError(e));
    }
  }

  String _mapFaceVerificationRuntimeError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('network') ||
        msg.contains('socket') ||
        msg.contains('connection') ||
        msg.contains('timed out')) {
      return 'Network issue during face verification. Check your connection and try again.';
    }
    if (msg.contains('camera')) {
      return 'Camera failed while verifying face. Reopen face verification and try again.';
    }
    return 'Unexpected error during face verification. Please try again.';
  }

  void _onFaceVerificationFailed(String message) {
    if (!mounted) return;
    HapticFeedback.vibrate();
    setState(() {
      _isFaceVerifying = false;
      _faceChallengePasssed = false;
      _trackedFaceRect = null;
      _faceStatusMessage = message;
    });

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && _currentStep == 'face') {
        _assignFaceChallenge();
        _startFaceLiveness();
      }
    });
  }

  Future<void> _stopFaceStream() async {
    if (_isFaceStreamActive && _cameraController != null) {
      try {
        await _cameraController!.stopImageStream();
      } catch (_) {}
      _isFaceStreamActive = false;
    }
  }

  Future<bool> _hasStoredFaceEmbedding() async {
    if (_pendingUserId == null) return false;
    if (await _embeddingService.hasEmbedding(_pendingUserId!)) return true;
    if (_pendingEmail != null &&
        _pendingEmail!.isNotEmpty &&
        await _embeddingService.hasEmbedding(_pendingEmail!)) {
      return true;
    }
    if (_pendingUserName != null &&
        _pendingUserName!.isNotEmpty &&
        await _embeddingService.hasEmbedding(_pendingUserName!)) {
      return true;
    }
    return false;
  }

  Future<List<double>?> _loadStoredFaceEmbedding() async {
    if (_pendingUserId == null) return null;

    final byId = await _embeddingService.loadEmbedding(_pendingUserId!);
    if (byId != null) return byId;

    if (_pendingEmail != null && _pendingEmail!.isNotEmpty) {
      final byEmail = await _embeddingService.loadEmbedding(_pendingEmail!);
      if (byEmail != null) {
        await _embeddingService.saveEmbedding(_pendingUserId!, byEmail);
        return byEmail;
      }
    }

    if (_pendingUserName != null && _pendingUserName!.isNotEmpty) {
      final byName = await _embeddingService.loadEmbedding(_pendingUserName!);
      if (byName != null) {
        await _embeddingService.saveEmbedding(_pendingUserId!, byName);
        return byName;
      }
    }

    return null;
  }

  InputImage? _convertFaceCameraImage(CameraImage image) {
    try {
      final camera = _cameraController!.description;
      final rotation =
          InputImageRotationValue.fromRawValue(camera.sensorOrientation) ??
              InputImageRotation.rotation0deg;
      final int width = image.width;
      final int height = image.height;

      if (Platform.isIOS) {
        final format = InputImageFormatValue.fromRawValue(image.format.raw);
        if (format == null) return null;
        final plane = image.planes.first;
        return InputImage.fromBytes(
          bytes: plane.bytes,
          metadata: InputImageMetadata(
            size: Size(width.toDouble(), height.toDouble()),
            rotation: rotation,
            format: format,
            bytesPerRow: plane.bytesPerRow,
          ),
        );
      }

      final yBytes = image.planes[0].bytes;
      final uBytes = image.planes[1].bytes;
      final vBytes = image.planes[2].bytes;
      final yRowStride = image.planes[0].bytesPerRow;
      final uvRowStride = image.planes[1].bytesPerRow;
      final uvPixelStride = image.planes[1].bytesPerPixel ?? 1;
      final nv21 = Uint8List(width * height + (width * height ~/ 2));
      int idx = 0;
      for (int row = 0; row < height; row++) {
        nv21.setRange(idx, idx + width, yBytes, row * yRowStride);
        idx += width;
      }
      for (int row = 0; row < height ~/ 2; row++) {
        for (int col = 0; col < width ~/ 2; col++) {
          final uvIndex = row * uvRowStride + col * uvPixelStride;
          nv21[idx++] = vBytes[uvIndex];
          nv21[idx++] = uBytes[uvIndex];
        }
      }
      return InputImage.fromBytes(
        bytes: nv21,
        metadata: InputImageMetadata(
          size: Size(width.toDouble(), height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: width,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  // ─── STEP 4: Save session & navigate ─────────────────────────────────────

  Future<void> _finalizeLogin() async {
    if (_pendingUserId == null) return;

    await SystemLogger.logLogin(
      userId: _pendingUserId!,
      userType: _userTypeForDb,
      userName: _pendingUserName ?? '',
    );

    await AuthService.setHasSeenOnboarding();
    await AuthService.saveLoginSession(
      email: _pendingEmail ?? '',
      role: widget.role,
      userId: _pendingUserId!,
      userName: _pendingUserName ?? '',
      studentId: widget.role == 'student' ? _pendingUserId! : null,
      facultyId: widget.role == 'faculty' ? _pendingUserId! : null,
      taId: widget.role == 'teacher_assistant' ? _pendingUserId! : null,
    );

    if (_rememberMe) {
      await AuthService.saveRememberedEmail(
          email: _idController.text.trim(), role: widget.role);
      await AuthService.saveRememberedPassword(
        password: _passwordController.text.trim(),
        role: widget.role,
      );
      await AuthService.saveOfflineCredentials(
        userId: _pendingUserId!,
        password: _passwordController.text.trim(),
        email: _pendingEmail ?? '',
        userName: _pendingUserName ?? '',
        role: widget.role,
      );
    } else {
      await AuthService.clearRememberedEmail(widget.role);
      await AuthService.clearOfflineCredentials(widget.role);
    }

    if (!mounted) return;

    if (_pendingIsOffline && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Row(children: [
          Icon(Icons.cloud_off_rounded, color: Colors.white),
          SizedBox(width: 12),
          Text('Offline'),
        ]),
        backgroundColor: AppColors.offlineOrange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ));
    }

    final auth = context.read<AppAuthState>();
    auth.setLoggedIn(
      role: widget.role,
      userName: _pendingUserName ?? '',
      email: _pendingEmail ?? '',
      userId: _pendingUserId!,
    );

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AppRoot()),
          (Route<dynamic> route) => false,
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline_rounded, color: Colors.white, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Text(message,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 14)),
        ),
      ]),
      backgroundColor: AppColors.accentRed,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 4),
    ));
  }

  // ─── Step counters ────────────────────────────────────────────────────────

  int get _totalSteps =>
      1 + (_biometricAvailable ? 1 : 0) + (_hasFaceEmbedding ? 1 : 0);

  int get _currentStepNumber {
    if (_currentStep == 'credentials') return 1;
    if (_currentStep == 'biometric') return 2;
    if (_currentStep == 'face') return _biometricAvailable ? 3 : 2;
    return 1;
  }

  // ─── BUILD ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;

    // Hero takes ~42% of screen, sheet the rest (slightly less than welcome
    // because we need room for the form)
    final heroHeight = size.height * 0.40;

    return Scaffold(
      backgroundColor: AppColors.primaryBlue,
      body: Stack(
        children: [
          // ── Dark navy hero background ────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight + 40,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0A2463),
                    AppColors.primaryBlue,
                    Color(0xFF1565C0),
                  ],
                ),
              ),
            ),
          ),

          // ── Decorative circles ───────────────────────────────────────────
          Positioned(
            top: -60,
            right: -60,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) => Transform.scale(
                scale: _pulse.value,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.06),
                      width: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -20,
            right: -20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.08),
                  width: 1,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: size.height * 0.55,
            left: -40,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.05),
                  width: 1,
                ),
              ),
            ),
          ),

          // ── Back button ──────────────────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, left: 16),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    if (_currentStep == 'face') {
                      _stopFaceStream();
                      _cameraController?.dispose();
                      _cameraController = null;
                      setState(() {
                        _isCameraReady = false;
                        _currentStep =
                        _biometricAvailable ? 'biometric' : 'credentials';
                        _biometricState = 'idle';
                      });
                      if (_biometricAvailable) _resetBiometricControllers();
                    } else if (_currentStep == 'biometric') {
                      _resetBiometricControllers();
                      setState(() {
                        _currentStep = 'credentials';
                        _biometricState = 'idle';
                      });
                    } else {
                      Navigator.pop(context);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.white.withOpacity(0.2), width: 1),
                    ),
                    child: const Icon(Icons.arrow_back_ios_new_rounded,
                        color: Colors.white, size: 18),
                  ),
                ),
              ),
            ),
          ),

          // ── Theme toggle + step badge (top-right) ───────────────────────
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 14, right: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.24),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.55),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Theme(
                        data: theme.copyWith(
                          iconTheme: const IconThemeData(
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        child: const ThemeToggleButton(
                          key: ValueKey('login_theme_toggle'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: Colors.white.withOpacity(0.3), width: 1),
                      ),
                      child: Text(
                        'Step $_currentStepNumber / $_totalSteps',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Hero content ─────────────────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 24 : 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 40), // offset for back btn

                    // Role icon with concentric rings
                    FadeTransition(
                      opacity: _logoFade,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Outer pulsing ring
                            AnimatedBuilder(
                              animation: _pulse,
                              builder: (_, __) => Transform.scale(
                                scale: _pulse.value,
                                child: Container(
                                  width: isMobile ? 100 : 120,
                                  height: isMobile ? 100 : 120,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.1),
                                      width: 1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Middle ring
                            Container(
                              width: isMobile ? 80 : 96,
                              height: isMobile ? 80 : 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.15),
                                  width: 1,
                                ),
                              ),
                            ),
                            // Icon circle
                            Container(
                              width: isMobile ? 62 : 74,
                              height: isMobile ? 62 : 74,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.2),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Image.asset("lib/images/MTI Logo.png",

                              )
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: isMobile ? 16 : 22),

                    // Title & subtitle
                    FadeTransition(
                      opacity: _textFade,
                      child: SlideTransition(
                        position: _textSlide,
                        child: Column(
                          children: [
                            Text(
                              'MODERN UNIVERSITY FOR TECHNOLOGY & INFORMATION',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.5),
                                fontSize: isMobile ? 9 : 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: isMobile ? 5 : 7),
                            ShaderMask(
                              shaderCallback: (bounds) =>
                                  const LinearGradient(
                                    colors: [Colors.white, Color(0xFFB3D4FF)],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  ).createShader(Rect.fromLTWH(
                                      0, 0, bounds.width, bounds.height)),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 300),
                                child: Text(
                                  _currentStep == 'credentials'
                                      ? '${widget.roleName} Login'
                                      : _currentStep == 'biometric'
                                      ? 'Verify Identity'
                                      : 'Face Check',
                                  key: ValueKey(_currentStep),
                                  style: TextStyle(
                                    fontSize: isMobile ? 28 : 36,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -1,
                                    height: 1.0,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                            SizedBox(height: isMobile ? 5 : 8),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: Text(
                                _currentStep == 'credentials'
                                    ? 'Enter your credentials to access ClassTrack'
                                    : _currentStep == 'biometric'
                                    ? Platform.isIOS
                                    ? 'Use Face ID or Touch ID to confirm it\'s you'
                                    : 'Use your fingerprint to confirm it\'s you'
                                    : 'Perform the liveness check below',
                                key: ValueKey('${_currentStep}sub'),
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.5),
                                  fontSize: isMobile ? 11 : 13,
                                  height: 1.4,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: isMobile ? 14 : 20),

                    // Security feature pills
                    FadeTransition(
                      opacity: _pillsFade,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _featurePill(Icons.lock_rounded, 'Secure', isMobile),
                          const SizedBox(width: 8),
                          _featurePill(
                              Icons.cloud_off_rounded, 'Offline', isMobile),
                          if (_biometricAvailable) ...[
                            const SizedBox(width: 8),
                            _featurePill(
                                Platform.isIOS
                                    ? Icons.face_rounded
                                    : Icons.fingerprint_rounded,
                                'Biometric',
                                isMobile),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Bottom sheet ─────────────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: FadeTransition(
              opacity: _sheetFade,
              child: SlideTransition(
                position: _sheetSlide,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: isMobile ? double.infinity : 520,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? colorScheme.surface : Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.18),
                        blurRadius: 40,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Handle bar
                        Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 4),
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: colorScheme.onSurface.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),

                        // Scrollable form area
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.of(context).size.height *
                                0.62,
                          ),
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              isMobile ? 20 : 32,
                              8,
                              isMobile ? 20 : 32,
                              isMobile ? 20 : 28,
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 400),
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0.05, 0),
                                        end: Offset.zero,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                              child: _currentStep == 'credentials'
                                  ? _buildCredentialsForm(
                                  theme, colorScheme, isDark, isMobile)
                                  : _currentStep == 'biometric'
                                  ? _buildBiometricStep(
                                  theme, colorScheme, isDark, isMobile)
                                  : _buildFaceStep(
                                  theme, colorScheme, isDark, isMobile),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Feature pill (matches WelcomeScreen) ────────────────────────────────

  Widget _featurePill(IconData icon, String label, bool isMobile) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 14,
        vertical: isMobile ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withOpacity(0.15),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: isMobile ? 12 : 14, color: Colors.white70),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: isMobile ? 10 : 11,
              color: Colors.white70,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ─── STEP 1 UI: Credentials ───────────────────────────────────────────────

  Widget _buildCredentialsForm(ThemeData theme, ColorScheme colorScheme,
      bool isDark, bool isMobile) {
    return Column(
      key: const ValueKey('credentials'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Section label (matches WelcomeScreen 'SIGN IN AS' style)
        Text(
          'CREDENTIALS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface.withOpacity(0.4),
            letterSpacing: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),

        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedTextField(
                controller: _idController,
                keyboardType: TextInputType.text,
                hintText: _idHint,
                prefixIcon: Icons.person_outline_rounded,
                primaryColor: AppColors.primaryBlue,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return widget.role == 'student'
                        ? 'Please enter your Email or Student ID'
                        : 'Please enter your Email or SSN';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              AnimatedTextField(
                controller: _passwordController,
                obscureText: !_isPasswordVisible,
                hintText: 'Password',
                prefixIcon: Icons.lock_outline_rounded,
                primaryColor: AppColors.secondaryOrange,
                suffixIcon: IconButton(
                  icon: Icon(
                    _isPasswordVisible
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    color: AppColors.tertiaryLightGray,
                    size: 22,
                  ),
                  onPressed: () =>
                      setState(() => _isPasswordVisible = !_isPasswordVisible),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter your password';
                  }
                  if (value.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // Remember me + Forgot password row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () =>
                          setState(() => _rememberMe = !_rememberMe),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: _rememberMe
                                    ? AppColors.primaryBlue
                                    : Colors.transparent,
                                border: Border.all(
                                  color: _rememberMe
                                      ? AppColors.primaryBlue
                                      : isDark
                                      ? Colors.grey.shade600
                                      : Colors.grey.shade400,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: _rememberMe
                                  ? const Icon(Icons.check_rounded,
                                  size: 16, color: Colors.white)
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                'Remember Me',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.tertiaryBlack,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        AdvancedSlidePageRoute(
                          page: ForgotPasswordScreen(
                              role: widget.role,
                              roleName: widget.roleName),
                          direction: SlideDirection.right,
                        )),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      minimumSize: const Size(48, 48),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Forgot Password?',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Login button — matches WelcomeScreen card style
              HoverScaleWidget(
                scale: 0.98,
                duration: const Duration(milliseconds: 150),
                onTap: _isLoading ? null : _handleCredentialsSubmit,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _isLoading ? null : _handleCredentialsSubmit,
                    borderRadius: BorderRadius.circular(16),
                    splashColor: Colors.white.withOpacity(0.3),
                    highlightColor: Colors.white.withOpacity(0.15),
                    child: Ink(
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryBlue.withOpacity(0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Container(
                        height: 56,
                        alignment: Alignment.center,
                        child: _isLoading
                            ? const LoadingAnimation(
                            size: 24, color: Colors.white)
                            : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.login_rounded,
                                color: Colors.white, size: 22),
                            const SizedBox(width: 10),
                            Text(
                              'Login',
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Security note
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_rounded,
                      size: 13,
                      color: isDark
                          ? Colors.grey.shade500
                          : AppColors.tertiaryLightGray),
                  const SizedBox(width: 5),
                  Text(
                    'Your credentials are transmitted securely.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? Colors.grey.shade500
                          : AppColors.tertiaryLightGray,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Info badges
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  _buildInfoBadge(
                    isDark: isDark,
                    theme: theme,
                    icon: Icons.cloud_off_rounded,
                    label: 'Offline supported',
                  ),
                  if (_biometricAvailable)
                    _buildInfoBadge(
                      isDark: isDark,
                      theme: theme,
                      icon: Platform.isIOS
                          ? Icons.face_rounded
                          : Icons.fingerprint_rounded,
                      label: _biometricLabel,
                      color: AppColors.primaryBlue,
                    ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Footer — matches WelcomeScreen
        Text(
          '© 2026 ClassTrack · Smart Education Solutions',
          style: TextStyle(
            fontSize: isMobile ? 10 : 11,
            color: colorScheme.onSurface.withOpacity(0.35),
            letterSpacing: 0.3,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildInfoBadge({
    required bool isDark,
    required ThemeData theme,
    required IconData icon,
    required String label,
    Color? color,
  }) {
    final c = color ?? (isDark ? Colors.grey.shade400 : Colors.grey.shade600);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey.shade800 : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 6),
          Text(label,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: c, fontWeight: FontWeight.w600, fontSize: 11)),
        ],
      ),
    );
  }

  // ─── STEP 2 UI: Biometric ─────────────────────────────────────────────────

  Widget _buildBiometricStep(ThemeData theme, ColorScheme colorScheme,
      bool isDark, bool isMobile) {
    final Color stateColor = _biometricState == 'success'
        ? AppColors.accentGreen
        : _biometricState == 'error'
        ? AppColors.accentRed
        : AppColors.primaryBlue;
    final IconData stateIcon = _biometricState == 'success'
        ? Icons.check_circle_rounded
        : _biometricState == 'error'
        ? Icons.error_rounded
        : Platform.isIOS
        ? Icons.face_rounded
        : Icons.fingerprint_rounded;
    final String stateLabel = _biometricState == 'scanning'
        ? 'Verifying…'
        : _biometricState == 'success'
        ? 'Identity verified'
        : _biometricState == 'error'
        ? 'Verification failed'
        : 'Ready to verify';

    return Column(
      key: const ValueKey('biometric'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'BIOMETRIC',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface.withOpacity(0.4),
            letterSpacing: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),

        // Ripple + icon
        SizedBox(
          width: 200,
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (_biometricState == 'scanning') ...[
                _buildRippleRing(stateColor, _biometricRipple1Animation, 190),
                _buildRippleRing(stateColor, _biometricRipple2Animation, 220),
                _buildRippleRing(stateColor, _biometricRipple3Animation, 250),
              ],
              AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                width: isMobile ? 120 : 150,
                height: isMobile ? 120 : 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: stateColor.withOpacity(isDark ? 0.15 : 0.07),
                  border: Border.all(
                      color: stateColor.withOpacity(0.35), width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: stateColor.withOpacity(
                          _biometricState == 'scanning' ? 0.45 : 0.18),
                      blurRadius:
                      _biometricState == 'scanning' ? 35 : 16,
                      spreadRadius:
                      _biometricState == 'scanning' ? 6 : 0,
                    ),
                  ],
                ),
              ),
              AnimatedBuilder(
                animation: Listenable.merge([
                  _biometricPulseController,
                  _biometricSuccessController
                ]),
                builder: (context, _) {
                  double scale = 1.0;
                  if (_biometricState == 'idle') {
                    scale = _biometricPulseAnimation.value;
                  }
                  if (_biometricState == 'success' ||
                      _biometricState == 'error') {
                    scale = _biometricSuccessAnimation.value;
                  }
                  return Transform.scale(
                    scale: scale,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: Icon(stateIcon,
                          key: ValueKey(stateIcon),
                          size: 90,
                          color: stateColor),
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(
            stateLabel,
            key: ValueKey(stateLabel),
            style: theme.textTheme.titleLarge?.copyWith(
              color: stateColor,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _biometricState == 'error'
              ? 'Authentication was not successful.\nTap below to try again.'
              : _biometricState == 'success'
              ? _hasFaceEmbedding
              ? 'Biometric confirmed. Proceeding to face check…'
              : 'Identity confirmed. Logging you in…'
              : Platform.isIOS
              ? 'Use Face ID or Touch ID to complete login.'
              : 'Use your fingerprint or face to complete login.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
            fontSize: 13,
            height: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shield_rounded,
                size: 13,
                color: isDark
                    ? Colors.grey.shade500
                    : AppColors.tertiaryLightGray),
            const SizedBox(width: 5),
            Text(
              'We never store your biometric data.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? Colors.grey.shade500
                    : AppColors.tertiaryLightGray,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Action button
        if (_biometricState == 'idle' || _biometricState == 'error')
          HoverScaleWidget(
            scale: 0.97,
            duration: const Duration(milliseconds: 150),
            onTap: _triggerBiometric,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _triggerBiometric,
                borderRadius: BorderRadius.circular(16),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: _biometricState == 'error'
                        ? LinearGradient(colors: [
                      AppColors.accentRed,
                      AppColors.accentRed.withOpacity(0.8)
                    ])
                        : AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: (_biometricState == 'error'
                            ? AppColors.accentRed
                            : AppColors.primaryBlue)
                            .withOpacity(0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Container(
                    width: double.infinity,
                    height: 54,
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _biometricState == 'error'
                              ? Icons.refresh_rounded
                              : Platform.isIOS
                              ? Icons.face_rounded
                              : Icons.fingerprint_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _biometricState == 'error'
                              ? 'Try Again'
                              : Platform.isIOS
                              ? 'Use Face ID or Touch ID'
                              : 'Use fingerprint or face',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

        if (_biometricState == 'scanning')
          Container(
            width: double.infinity,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
              border:
              Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
            ),
            child: Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  LoadingAnimation(size: 20, color: AppColors.primaryBlue),
                  const SizedBox(width: 12),
                  Text(
                    'Verifying identity…',
                    style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w600,
                        fontSize: 14),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 14),
        TextButton.icon(
          onPressed: () {
            _resetBiometricControllers();
            setState(() {
              _currentStep = 'credentials';
              _biometricState = 'idle';
            });
          },
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          icon: Icon(Icons.arrow_back_rounded,
              size: 17,
              color:
              isDark ? Colors.grey.shade400 : Colors.grey.shade600),
          label: Text(
            'Back to login',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '© 2026 ClassTrack · Smart Education Solutions',
          style: TextStyle(
            fontSize: 10,
            color: colorScheme.onSurface.withOpacity(0.35),
            letterSpacing: 0.3,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // ─── STEP 3 UI: Face Verification ─────────────────────────────────────────

  Widget _buildFaceStep(ThemeData theme, ColorScheme colorScheme,
      bool isDark, bool isMobile) {
    final bool isFailed = !_faceChallengePasssed &&
        !_isFaceVerifying &&
        (_faceStatusMessage.contains('does not match') ||
            _faceStatusMessage.contains('went wrong') ||
            _faceStatusMessage.contains('Could not'));

    final Color meshColor = _faceChallengePasssed
        ? Colors.green
        : _isFaceVerifying
        ? Colors.blue
        : _trackedFaceRect != null
        ? Colors.cyanAccent
        : Colors.white54;

    return Column(
      key: const ValueKey('face'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'FACE VERIFICATION',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface.withOpacity(0.4),
            letterSpacing: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 14),

        // Camera card — dark surface to match hero
        Container(
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withOpacity(0.08)
                  : Colors.black.withOpacity(0.12),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.5 : 0.15),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Camera preview
              SizedBox(
                height: isMobile ? 240 : 290,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_isCameraReady && _cameraController != null)
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: _cameraController!.value.previewSize?.height ??
                                  MediaQuery.of(context).size.width,
                              height: _cameraController!.value.previewSize?.width ??
                                  (isMobile ? 240 : 290),
                              child: CameraPreview(_cameraController!),
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        color: Colors.black,
                        child: const Center(
                          child: CircularProgressIndicator(
                              color: Colors.white),
                        ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withOpacity(0.28),
                                Colors.transparent,
                                Colors.black.withOpacity(0.35),
                              ],
                              stops: const [0.0, 0.45, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_isCameraReady)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: PolygonFramePainter(
                            color: meshColor,
                            faceRect: _trackedFaceRect,
                          ),
                        ),
                      ),
                    // No face hint
                    if (_trackedFaceRect == null &&
                        !_isFaceVerifying &&
                        !_faceChallengePasssed)
                      Positioned(
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.62),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: Colors.white.withOpacity(0.15)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.center_focus_strong_rounded,
                                  color: Colors.white70, size: 13),
                              SizedBox(width: 6),
                              Text(
                                'No face detected — move into frame',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                    // Challenge pill
                    if (_currentFaceChallenge != null &&
                        !_faceChallengePasssed &&
                        !_isFaceVerifying)
                      Positioned(
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withOpacity(0.92),
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryBlue.withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              )
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.assistant_direction_rounded,
                                  color: Colors.white, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                _faceChallengeText,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    // Liveness confirmed pill
                    if (_faceChallengePasssed)
                      Positioned(
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.green.withOpacity(0.88),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle,
                                  color: Colors.white, size: 16),
                              SizedBox(width: 6),
                              Text('Liveness Confirmed!',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Bottom panel
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                color: Colors.black,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _faceStatusMessage,
                        key: ValueKey(_faceStatusMessage),
                        style: TextStyle(
                          color: _faceChallengePasssed
                              ? Colors.green
                              : isFailed
                              ? Colors.redAccent
                              : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (_isFaceVerifying) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(
                        backgroundColor: Colors.grey,
                        color: Colors.blue,
                      ),
                    ],
                    if (!_faceChallengePasssed && !_isFaceVerifying) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Detection is automatic — just perform the action',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.4),
                            fontSize: 11),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 10),
                    // 3-factor badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: Colors.green.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.security_rounded,
                              color: Colors.green, size: 12),
                          const SizedBox(width: 6),
                          Text(
                            '3-factor: Password + Biometric + Face',
                            style: TextStyle(
                                color: Colors.green.withOpacity(0.9),
                                fontSize: 10,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),
        TextButton.icon(
          onPressed: () {
            _stopFaceStream();
            _cameraController?.dispose();
            _cameraController = null;
            setState(() {
              _isCameraReady = false;
              _currentStep =
              _biometricAvailable ? 'biometric' : 'credentials';
              _biometricState = 'idle';
            });
            if (_biometricAvailable) _resetBiometricControllers();
          },
          style: TextButton.styleFrom(
            padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          icon: Icon(Icons.arrow_back_rounded,
              size: 16,
              color: isDark
                  ? Colors.grey.shade400
                  : Colors.grey.shade600),
          label: Text(
            'Back',
            style: TextStyle(
                color: isDark
                    ? Colors.grey.shade400
                    : Colors.grey.shade600,
                fontSize: 13,
                fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '© 2026 ClassTrack · Smart Education Solutions',
          style: TextStyle(
            fontSize: 10,
            color: colorScheme.onSurface.withOpacity(0.35),
            letterSpacing: 0.3,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // ─── Shared widgets ───────────────────────────────────────────────────────

  Widget _buildRippleRing(
      Color color, Animation<double> animation, double maxSize) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final v = animation.value;
        return Container(
          width: maxSize * v,
          height: maxSize * v,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border:
            Border.all(color: color.withOpacity((1 - v) * 0.5), width: 2),
          ),
        );
      },
    );
  }
}