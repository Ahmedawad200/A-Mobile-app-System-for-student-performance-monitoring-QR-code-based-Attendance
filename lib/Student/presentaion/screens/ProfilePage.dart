import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import '../../../face recognition_  my version/addFace.dart';
import '../blocs/profile_cubit/profile_cubit.dart';
import '../blocs/profile_cubit/profile_state.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../../shared/widgets/skeleton/skeleton_screens.dart';
import '../../../services/secure_storage_service.dart';
import '../../../services/storage_keys.dart';

class _ProfileTemplate {
  final String name;
  final List<Color> gradient;

  const _ProfileTemplate({
    required this.name,
    required this.gradient,
  });
}

class ProfilePage extends StatefulWidget {
  final String studentId;
  final bool requireFirstRunTutorial;
  final Future<void> Function()? onFirstRunTutorialCompleted;
  final bool isVisibleForTutorial;

  const ProfilePage({
    super.key,
    required this.studentId,
    this.requireFirstRunTutorial = false,
    this.onFirstRunTutorialCompleted,
    this.isVisibleForTutorial = true,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  String? _profileImageUrl;
  ImageProvider? _profileImageProvider;
  final ImagePicker _picker = ImagePicker();
  bool _isUploadingImage = false;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late AnimationController _headerFxController;

  bool _isOfflineMode = false;
  DateTime? _lastSyncTime;
  Map<String, dynamic>? _cachedProfile;

  String? _faceRegisteredSemester;
  String? _currentSemester;
  bool _canRegisterFace = false;
  int _templateIndex = 0;
  static final Map<String, ImageProvider> _profileImageCache = {};
  final GlobalKey _faceRegisterTargetKey = GlobalKey();
  final ScrollController _profileScrollController = ScrollController();
  bool _tutorialFlowStarted = false;
  bool _tutorialCompleted = false;
  bool _faceCoachVisible = false;
  int _faceCoachRetryCount = 0;
  bool _openingFaceRegistrationFromCoach = false;
  TutorialCoachMark? _faceFocusCoach;

  // ── Key stored in SecureStorage to detect a fresh install ──────────────────
  // On Android, SecureStorage (EncryptedSharedPreferences / Keystore) is
  // cleared when the app is uninstalled, so this flag will be absent after
  // a reinstall even though the Supabase record still exists.
  static String _installFlagKey(String studentId) =>
      'app_installed_flag_$studentId';

  static const List<_ProfileTemplate> _dashboardTemplates = [
    _ProfileTemplate(
      name: 'Blue',
      gradient: [Color(0xFF3B82F6), Color(0xFF2563EB)],
    ),
    _ProfileTemplate(
      name: 'Green',
      gradient: [Color(0xFF10B981), Color(0xFF059669)],
    ),
    _ProfileTemplate(
      name: 'Orange',
      gradient: [Color(0xFFF59E0B), Color(0xFFEA580C)],
    ),
    _ProfileTemplate(
      name: 'Purple',
      gradient: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
    ),
    _ProfileTemplate(
      name: 'Teal',
      gradient: [Color(0xFF14B8A6), Color(0xFF0F766E)],
    ),
    _ProfileTemplate(
      name: 'Sunset',
      gradient: [Color(0xFFF97316), Color(0xFFEC4899)],
    ),
  ];

  List<Color> get _activeTemplateGradient =>
      _dashboardTemplates[_templateIndex.clamp(0, _dashboardTemplates.length - 1)]
          .gradient;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );
    _headerFxController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..repeat(reverse: true);
    _fadeController.forward();
    _initializeData();
  }

  @override
  void didUpdateWidget(covariant ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isVisibleForTutorial &&
        widget.isVisibleForTutorial &&
        widget.requireFirstRunTutorial &&
        !_tutorialCompleted) {
      _maybeStartMandatoryTutorial();
    }
    if (!oldWidget.requireFirstRunTutorial &&
        widget.requireFirstRunTutorial &&
        widget.isVisibleForTutorial &&
        !_tutorialCompleted) {
      _tutorialFlowStarted = false;
      _maybeStartMandatoryTutorial();
    }
  }

  Future<void> _initializeData() async {
    // Must run before _checkFaceRegistrationStatus so that the Supabase record
    // is already cleared before we read it back.
    await _resetFaceIfReinstalled();

    await _loadCachedData();
    await _loadTemplateChoice();
    await _loadProfileImage();
    await _checkFaceRegistrationStatus();
    _loadProfileData();
    _maybeStartMandatoryTutorial();
  }

  // ── Reinstall detection ────────────────────────────────────────────────────
  /// Checks whether the app was just reinstalled by looking for an install
  /// flag in SecureStorage (which is wiped on uninstall on both Android and
  /// iOS).  If the flag is absent but a `face_registered_semester` value
  /// exists in Supabase, we clear it so the student must re-register their
  /// face on the new installation.
  Future<void> _resetFaceIfReinstalled() async {
    try {
      final flagKey = _installFlagKey(widget.studentId);
      final flag = await SecureStorageService.getString(flagKey);

      if (flag != null) {
        // App was not reinstalled — nothing to do.
        return;
      }

      // First launch after a fresh install (or first ever launch).
      // Clear the face_registered_semester in Supabase so the student
      // is prompted to re-register on this device.
      await _supabase
          .from('student')
          .update({'face_registered_semester': null}).eq(
          'studentid', widget.studentId);

      // Write the install flag so we only do this once per install.
      await SecureStorageService.setString(flagKey, '1');

      debugPrint(
          '[ProfilePage] Fresh install detected — face_registered_semester reset for ${widget.studentId}');
    } catch (e) {
      // Network might be unavailable on first launch; that is fine — we simply
      // do not set the flag, so we will retry on the next cold start when
      // connectivity is available.
      debugPrint('[ProfilePage] Could not reset face on reinstall: $e');
    }
  }

  // ─── Tutorial helpers ──────────────────────────────────────────────────────

  void _maybeStartMandatoryTutorial() {
    if (!widget.isVisibleForTutorial ||
        !widget.requireFirstRunTutorial ||
        _tutorialFlowStarted ||
        !mounted) {
      return;
    }
    if (_isFaceRegisteredNow) {
      _completeTutorialIfReady();
      return;
    }
    _tutorialFlowStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startFaceFocusCoachMark();
    });
  }

  bool get _isFaceRegisteredNow =>
      !_canRegisterFace && (_faceRegisteredSemester?.isNotEmpty ?? false);

  Future<void> _completeTutorialIfReady() async {
    if (_tutorialCompleted) return;
    _tutorialCompleted = true;
    if (widget.onFirstRunTutorialCompleted != null) {
      await widget.onFirstRunTutorialCompleted!.call();
    }
    if (!mounted) return;
    _showSnackBar('Tutorial completed successfully.', isError: false);
  }

  Future<void> _startFaceFocusCoachMark() async {
    if (!mounted || _faceCoachVisible) return;
    if (_faceRegisterTargetKey.currentContext == null) {
      _tutorialFlowStarted = false;
      if (_faceCoachRetryCount < 8) {
        _faceCoachRetryCount++;
        Future.delayed(const Duration(milliseconds: 220), () {
          if (mounted) _maybeStartMandatoryTutorial();
        });
      }
      return;
    }
    await Scrollable.ensureVisible(
      _faceRegisterTargetKey.currentContext!,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: 0.55,
    );
    if (!mounted) return;
    _faceCoachRetryCount = 0;
    _faceCoachVisible = true;

    final coach = TutorialCoachMark(
      targets: [
        TargetFocus(
          identify: 'student_face_register_focus',
          keyTarget: _faceRegisterTargetKey,
          shape: ShapeLightFocus.RRect,
          radius: 16,
          enableTargetTab: true,
          enableOverlayTab: false,
          contents: [
            TargetContent(
              align: ContentAlign.top,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.primaryBlue.withOpacity(0.2)),
                ),
                child: const Text(
                  'Face registration is required. Tap this button to continue onboarding.',
                  style: TextStyle(
                    color: Color(0xFF1E293B),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      colorShadow: Colors.black,
      opacityShadow: 0.68,
      hideSkip: true,
      disableBackButton: true,
      pulseEnable: true,
      pulseAnimationDuration: const Duration(milliseconds: 760),
      onClickTarget: (_) async {
        if (_isOfflineMode) {
          _showSnackBar('Cannot register face while offline', isError: true);
          return;
        }
        _openingFaceRegistrationFromCoach = true;
        _faceFocusCoach?.finish();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (mounted) _openRegisterFace();
      },
      onFinish: () {
        _faceCoachVisible = false;
        final openedFromCoach = _openingFaceRegistrationFromCoach;
        _openingFaceRegistrationFromCoach = false;
        if (openedFromCoach) return;
        if (_isFaceRegisteredNow) {
          _completeTutorialIfReady();
        } else {
          _tutorialFlowStarted = false;
          Future.delayed(const Duration(milliseconds: 260), () {
            if (mounted) _maybeStartMandatoryTutorial();
          });
        }
      },
      onSkip: () => false,
    );
    _faceFocusCoach = coach;
    coach.show(context: context);
  }

  // ─── Template ─────────────────────────────────────────────────────────────

  Future<void> _loadTemplateChoice() async {
    try {
      final key = StorageKeys.studentDashboardTemplate(widget.studentId);
      final saved = await SecureStorageService.getInt(key);
      if (!mounted) return;
      setState(() {
        _templateIndex =
            (saved ?? 0).clamp(0, _dashboardTemplates.length - 1);
      });
    } catch (_) {}
  }

  Future<void> _saveTemplateChoice(int index) async {
    final key = StorageKeys.studentDashboardTemplate(widget.studentId);
    await SecureStorageService.setInt(key, index);
  }

  Future<void> _openTemplatePicker(BuildContext context) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final isDark =
            Theme.of(sheetContext).brightness == Brightness.dark;
        final bg = isDark ? AppColors.bgCard : Colors.white;
        return Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.12),
                blurRadius: 18,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Choose dashboard template',
                style: Theme.of(sheetContext)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _dashboardTemplates.length,
                  separatorBuilder: (_, __) =>
                  const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final t = _dashboardTemplates[i];
                    final active = i == _templateIndex;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(sheetContext, i),
                      child: Container(
                        width: 130,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: active
                                ? AppColors.accentGreen
                                : (isDark
                                ? Colors.white12
                                : Colors.black12),
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: t.gradient,
                                  ),
                                  borderRadius:
                                  BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                              const EdgeInsets.only(bottom: 8),
                              child: Text(
                                t.name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? AppColors.accentGreen
                                      : (isDark
                                      ? AppColors.textPrimaryDark
                                      : AppColors.tertiaryBlack),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selected != null && selected != _templateIndex) {
      setState(() => _templateIndex = selected);
      await _saveTemplateChoice(selected);
    }
  }

  // ─── Cache ────────────────────────────────────────────────────────────────

  Future<void> _loadCachedData() async {
    try {
      final cachedProfileJson = await SecureStorageService.getString(
        'cached_profile_data_${widget.studentId}',
      );
      if (cachedProfileJson != null) {
        _cachedProfile = jsonDecode(cachedProfileJson);
      }
      final cachedImageUrl = await SecureStorageService.getString(
        'cached_profile_image_${widget.studentId}',
      );
      if (cachedImageUrl != null && cachedImageUrl.isNotEmpty) {
        _profileImageUrl = cachedImageUrl;
        _profileImageProvider = _getCachedProvider(cachedImageUrl);
      }
      final lastSyncRaw = await SecureStorageService.getString(
        'last_sync_time_profile_${widget.studentId}',
      );
      final lastSync = int.tryParse(lastSyncRaw ?? '');
      if (lastSync != null) {
        _lastSyncTime = DateTime.fromMillisecondsSinceEpoch(lastSync);
      }
      if (mounted && _cachedProfile != null) setState(() {});
    } catch (e) {
      debugPrint('Error loading cached profile data: $e');
    }
  }

  Future<void> _saveProfileData(dynamic student) async {
    try {
      Map<String, dynamic>? profileMap;
      if (student is Map) {
        profileMap = student.cast<String, dynamic>();
      } else {
        profileMap = {
          'id': student.id,
          'fullName': student.fullName,
          'email': student.email,
          'phone': student.phone,
          'major': student.major,
          'gpa': student.gpa,
          'academicLevel': student.academicLevel,
        };
      }
      await SecureStorageService.setString(
        'cached_profile_data_${widget.studentId}',
        jsonEncode(profileMap),
      );
      await SecureStorageService.setString(
        'last_sync_time_profile_${widget.studentId}',
        DateTime.now().millisecondsSinceEpoch.toString(),
      );
      if (_profileImageUrl != null && _profileImageUrl!.isNotEmpty) {
        await SecureStorageService.setString(
          'cached_profile_image_${widget.studentId}',
          _profileImageUrl!,
        );
      }
      setState(() {
        _cachedProfile = profileMap;
        _lastSyncTime = DateTime.now();
        _isOfflineMode = false;
      });
    } catch (e) {
      debugPrint('Error saving cached profile data: $e');
    }
  }

  void _loadProfileData() {
    try {
      setState(() => _isOfflineMode = false);
      context
          .read<StudentProfileCubit>()
          .loadStudentProfile(widget.studentId);
    } catch (e) {
      debugPrint('Error loading profile data: $e');
      setState(() => _isOfflineMode = true);
    }
  }

  // ─── Image ────────────────────────────────────────────────────────────────

  Future<void> _loadProfileImage() async {
    try {
      final cachedUrl = await SecureStorageService.getString(
        'cached_profile_image_${widget.studentId}',
      );
      if (cachedUrl != null && cachedUrl.isNotEmpty) {
        if (mounted) {
          setState(() {
            _profileImageUrl = cachedUrl;
            _profileImageProvider = _getCachedProvider(cachedUrl);
          });
        }
        unawaited(_warmProfileImage(cachedUrl));
      }
      final response = await _supabase
          .from('student')
          .select('profileimageurl')
          .eq('studentid', widget.studentId)
          .single();
      final imageUrl = response['profileimageurl'] as String?;
      if (mounted && imageUrl != null && imageUrl.isNotEmpty) {
        setState(() {
          _profileImageUrl = imageUrl;
          _profileImageProvider = _getCachedProvider(imageUrl);
        });
        unawaited(_warmProfileImage(imageUrl));
        await SecureStorageService.setString(
          'cached_profile_image_${widget.studentId}',
          imageUrl,
        );
      }
    } catch (e) {
      debugPrint('Error loading profile image: $e');
      setState(() => _isOfflineMode = true);
    }
  }

  // ─── Face registration ────────────────────────────────────────────────────

  Future<void> _checkFaceRegistrationStatus() async {
    try {
      final response = await _supabase
          .from('student')
          .select('face_registered_semester')
          .eq('studentid', widget.studentId)
          .single();

      final registered =
      response['face_registered_semester'] as String?;

      final enrollmentResponse = await _supabase
          .from('lectureenrollment')
          .select('lecturecourseoffering(semester, academicyear)')
          .eq('studentid', widget.studentId)
          .limit(1)
          .maybeSingle();

      String? currentSem;
      if (enrollmentResponse != null) {
        final offering =
        enrollmentResponse['lecturecourseoffering'];
        if (offering != null) {
          currentSem =
          '${offering['semester']} ${offering['academicyear']}';
        }
      }

      if (mounted) {
        setState(() {
          _faceRegisteredSemester = registered;
          _currentSemester = currentSem;
          _canRegisterFace =
          (registered == null || registered.trim().isEmpty);
        });
      }
    } catch (e) {
      debugPrint('Error checking face registration status: $e');
      if (mounted) setState(() => _canRegisterFace = true);
    }
  }

  Future<void> _refreshData() async {
    try {
      setState(() => _isOfflineMode = false);
      await Future.wait([
        _loadProfileImage(),
        _checkFaceRegistrationStatus(),
        context
            .read<StudentProfileCubit>()
            .loadStudentProfile(widget.studentId),
      ]);
    } catch (e) {
      debugPrint('Error refreshing profile data: $e');
      setState(() => _isOfflineMode = true);
      if (mounted) {
        _showSnackBar('No internet connection. Showing cached data.',
            isError: true, icon: Icons.wifi_off);
      }
    }
  }

  void _openRegisterFace() async {
    if (_isOfflineMode) {
      _showSnackBar('Cannot register face while offline',
          isError: true);
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddFaceScreen(studentName: widget.studentId),
      ),
    );

    if (result == true && mounted) {
      try {
        await _supabase.from('student').update(
            {'face_registered_semester': _currentSemester}).eq(
            'studentid', widget.studentId);

        setState(() {
          _faceRegisteredSemester = _currentSemester;
          _canRegisterFace = false;
        });
      } catch (e) {
        debugPrint('Error saving face registration semester: $e');
      }
      _showSnackBar('Face registered successfully!', isError: false);
      if (widget.requireFirstRunTutorial) {
        _completeTutorialIfReady();
      }
    } else if (widget.requireFirstRunTutorial && mounted) {
      _showSnackBar(
          'You must register your face to continue onboarding.',
          isError: true);
      _tutorialFlowStarted = false;
      Future.delayed(const Duration(milliseconds: 220), () {
        if (mounted) _maybeStartMandatoryTutorial();
      });
    }
  }

  String _formatLastSync(DateTime time) {
    final now = DateTime.now();
    final difference = now.difference(time);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  @override
  void dispose() {
    _profileScrollController.dispose();
    _headerFxController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  // ─── Image picking ────────────────────────────────────────────────────────

  Future<void> _pickImage() async {
    if (_isOfflineMode) {
      _showSnackBar('Cannot upload images while offline',
          isError: true);
      return;
    }
    try {
      final ImageSource? source = await showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (BuildContext context) {
          return _buildImageSourceSheet(context);
        },
      );
      if (source == null) return;
      setState(() => _isUploadingImage = true);
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (image != null) {
        await _uploadImageToSupabase(image);
      } else {
        setState(() => _isUploadingImage = false);
      }
    } catch (e) {
      setState(() => _isUploadingImage = false);
      if (mounted) {
        _showSnackBar(
            ErrorMessages.toUserMessage(e.toString()),
            isError: true);
      }
    }
  }

  Widget _buildImageSourceSheet(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius:
        const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Text(
                'Choose Profile Photo',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.camera_alt_rounded,
                    color: Colors.white, size: 20),
              ),
              title: const Text('Take Photo'),
              subtitle: const Text('Use your camera'),
              onTap: () =>
                  Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    gradient: AppColors.secondaryGradient,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.photo_library_rounded,
                    color: Colors.white, size: 20),
              ),
              title: const Text('Choose from Gallery'),
              subtitle: const Text('Pick an existing photo'),
              onTap: () =>
                  Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadImageToSupabase(XFile image) async {
    try {
      final bytes = await image.readAsBytes();
      final fileExt = image.path.split('.').last;
      final fileName =
          '${widget.studentId}_${DateTime.now().millisecondsSinceEpoch}.$fileExt';
      final filePath = 'profile_images/$fileName';
      await _supabase.storage.from('app-media').uploadBinary(
        filePath,
        bytes,
        fileOptions: FileOptions(
            contentType: 'image/$fileExt', upsert: true),
      );
      final imageUrl =
      _supabase.storage.from('app-media').getPublicUrl(filePath);
      await _supabase
          .from('student')
          .update({'profileimageurl': imageUrl}).eq(
          'studentid', widget.studentId);
      await SecureStorageService.setString(
        'cached_profile_image_${widget.studentId}',
        imageUrl,
      );
      if (mounted) {
        setState(() {
          _profileImageUrl = imageUrl;
          _profileImageProvider = _getCachedProvider(imageUrl);
          _isUploadingImage = false;
        });
        unawaited(_warmProfileImage(imageUrl));
        _showSnackBar('Profile photo updated!', isError: false);
      }
    } catch (e) {
      setState(() => _isUploadingImage = false);
      if (mounted) {
        _showSnackBar(
            ErrorMessages.toUserMessage(e.toString()),
            isError: true);
      }
      debugPrint('Error uploading image: $e');
    }
  }

  void _showSnackBar(String message,
      {required bool isError, IconData? icon}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              icon ??
                  (isError
                      ? Icons.error_outline
                      : Icons.check_circle_rounded),
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
                child: Text(message,
                    style: const TextStyle(fontSize: 14))),
          ],
        ),
        backgroundColor:
        isError ? AppColors.accentRed : AppColors.accentGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ─── Build helpers ────────────────────────────────────────────────────────

  Widget _buildHeroHeader(ThemeData theme, ColorScheme colorScheme,
      String fullName, String major) {
    final templateGradient = _activeTemplateGradient;
    return AnimatedBuilder(
      animation: _headerFxController,
      builder: (_, __) {
        final shouldReduceMotion =
            MediaQuery.maybeOf(context)?.disableAnimations ??
                WidgetsBinding
                    .instance
                    .platformDispatcher
                    .accessibilityFeatures
                    .disableAnimations;
        final fxValue =
        shouldReduceMotion ? 0.5 : _headerFxController.value;
        final topLeftShift = (fxValue - 0.5) * 16;
        final topRightShift = (0.5 - fxValue) * 13;
        final bottomShift = (fxValue - 0.5) * 16;
        final microShiftA = (fxValue - 0.5) * 9;
        final microShiftB = (0.5 - fxValue) * 7;
        final microShiftC = (fxValue - 0.5) * 6;
        final blendA = templateGradient.first
            .withOpacity(0.44 + (fxValue * 0.12));
        final blendB = templateGradient.last
            .withOpacity(0.36 + (fxValue * 0.10));
        final highlightA =
        Color.alphaBlend(Colors.white.withOpacity(0.36), blendA);
        final highlightB =
        Color.alphaBlend(Colors.white.withOpacity(0.30), blendB);
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: double.infinity,
              height: 140,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: templateGradient,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Stack(
                children: [
                  Positioned(
                    top: -42 + topLeftShift,
                    left: -30 - (topLeftShift * 0.6),
                    child: Container(
                      width: 142,
                      height: 142,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            highlightA,
                            blendB.withOpacity(0.0)
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Positioned(
                    top: -20 + topRightShift,
                    right: -16 + (topRightShift * 0.4),
                    child: Container(
                      width: 108,
                      height: 108,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            highlightB,
                            blendA.withOpacity(0.0),
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -26 + bottomShift,
                    right: 46,
                    child: Transform.rotate(
                      angle: -0.35,
                      child: Container(
                        width: 118,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              highlightA.withOpacity(0.60),
                              highlightB.withOpacity(0.28),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12 + (topLeftShift * 0.4),
                    left: 26,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.14),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 26 +
                        (topRightShift * 0.35) +
                        (microShiftA * 0.30),
                    left: 96 + (microShiftB * 0.25),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.13),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 14 +
                        (bottomShift * 0.25) +
                        (microShiftC * 0.20),
                    left: 42 - (microShiftA * 0.25),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.15),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 18 +
                        (topLeftShift * 0.2) +
                        (microShiftB * 0.22),
                    right: 74 + (microShiftC * 0.22),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.12),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 10 +
                        (bottomShift * 0.30) -
                        (microShiftB * 0.24),
                    right: 118 - (microShiftA * 0.20),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.16),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          fullName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          major.isNotEmpty ? major : 'Student',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.75),
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _openTemplatePicker(context),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: Colors.white.withOpacity(0.28)),
                    ),
                    child: const Icon(
                      Icons.wallpaper_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -52,
              child: _buildProfileAvatar(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProfileAvatar() {
    final templateGradient = _activeTemplateGradient;
    return GestureDetector(
      onTap: _isUploadingImage ? null : _pickImage,
      child: Stack(
        children: [
          Hero(
            tag: 'profile_image_${widget.studentId}',
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: templateGradient,
                ),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: CircleAvatar(
                radius: 52,
                backgroundColor: Colors.white,
                backgroundImage: _profileImageProvider,
                child: _profileImageUrl == null
                    ? const Icon(Icons.person,
                    size: 52, color: Colors.grey)
                    : null,
              ),
            ),
          ),
          if (_isUploadingImage)
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0x80000000),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5),
                ),
              ),
            ),
          if (!_isUploadingImage && !_isOfflineMode)
            Positioned(
              bottom: 2,
              right: 2,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: AppColors.secondaryGradient,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.camera_alt_rounded,
                    color: Colors.white, size: 16),
              ),
            ),
        ],
      ),
    );
  }

  ImageProvider _getCachedProvider(String imageUrl) {
    return _profileImageCache.putIfAbsent(
        imageUrl, () => NetworkImage(imageUrl));
  }

  Future<void> _warmProfileImage(String imageUrl) async {
    if (!mounted) return;
    final provider = _getCachedProvider(imageUrl);
    try {
      await precacheImage(provider, context);
    } catch (_) {}
  }

  Widget _buildIdCard(ThemeData theme, ColorScheme colorScheme,
      String studentId) {
    return Container(
      padding:
      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.primary.withOpacity(0.15),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.badge_outlined,
                color: Colors.white, size: 16),
          ),
          const SizedBox(width: 10),
          Text(
            studentId,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.accentGreen.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Active',
              style: TextStyle(
                color: AppColors.accentGreen,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(ThemeData theme, ColorScheme colorScheme,
      Map<String, dynamic> studentData) {
    final gpa = (studentData['gpa'] ?? 0.0).toDouble();
    final level = studentData['academicLevel'] ?? 0;
    final major = (studentData['major'] ?? '--') as String;
    final majorWords =
    major.split(' ').where((String w) => w.isNotEmpty).toList();
    final majorDisplay = majorWords.length == 1
        ? major.toUpperCase()
        : majorWords
        .take(2)
        .map((String w) => w[0].toUpperCase())
        .join();

    return Row(
      children: [
        _statChip(
          theme: theme,
          colorScheme: colorScheme,
          label: 'Level',
          value: level.toString(),
          valueColor: colorScheme.primary,
        ),
        const SizedBox(width: 10),
        _statChip(
          theme: theme,
          colorScheme: colorScheme,
          label: 'Major',
          value: majorDisplay.isNotEmpty ? majorDisplay : '--',
          valueColor: colorScheme.primary,
        ),
        const SizedBox(width: 10),
        _statChip(
          theme: theme,
          colorScheme: colorScheme,
          label: 'GPA',
          value: gpa.toStringAsFixed(2),
          valueColor: _getGPAColor(gpa),
        ),
      ],
    );
  }

  Widget _statChip({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.primary.withOpacity(0.1),
            width: 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface.withOpacity(0.55),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineBanner(ThemeData theme) {
    if (!_isOfflineMode) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding:
      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFF59E0B), Color(0xFFEF6C00)],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF6C00).withOpacity(0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded,
              color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Offline mode',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (_lastSyncTime != null)
                  Text(
                    'Last synced ${_formatLastSync(_lastSyncTime!)}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _refreshData,
            icon: const Icon(Icons.refresh_rounded,
                size: 16, color: Colors.white),
            label: const Text('Retry',
                style:
                TextStyle(color: Colors.white, fontSize: 12)),
            style: TextButton.styleFrom(
              backgroundColor: Colors.white.withOpacity(0.14),
              padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(
      String text, ThemeData theme, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface.withOpacity(0.5),
          letterSpacing: 0.8,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _infoRow({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String value,
    Color? valueColor,
    bool isMissing = false,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 1),
        padding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border(
            bottom: BorderSide(
              color: colorScheme.primary.withOpacity(0.07),
              width: 1,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: isMissing
                  ? colorScheme.onSurface.withOpacity(0.3)
                  : colorScheme.primary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withOpacity(0.5),
                      fontSize: 11,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: isMissing
                          ? FontWeight.w400
                          : FontWeight.w600,
                      color: isMissing
                          ? colorScheme.onSurface.withOpacity(0.35)
                          : (valueColor ?? colorScheme.onSurface),
                      fontStyle: isMissing
                          ? FontStyle.italic
                          : FontStyle.normal,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.add_circle_outline_rounded,
                  size: 18,
                  color: colorScheme.primary.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }

  Widget _infoCardGroup(
      {required List<Widget> children,
        required ColorScheme colorScheme}) {
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.primary.withOpacity(0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _buildFaceRegistrationSection(
      ThemeData theme, ColorScheme colorScheme) {
    if (widget.requireFirstRunTutorial && !_isFaceRegisteredNow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.accentRed.withOpacity(0.11),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: AppColors.accentRed.withOpacity(0.45)),
            ),
            child: Text(
              'Onboarding pending: face registration is required to finish setup.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.accentRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _buildFaceRegistrationButton(theme, colorScheme),
        ],
      );
    }

    return _buildFaceRegistrationButton(theme, colorScheme);
  }

  Widget _buildFaceRegistrationButton(
      ThemeData theme, ColorScheme colorScheme) {
    final needsOnboardingFace =
        widget.requireFirstRunTutorial && !_isFaceRegisteredNow;
    if (!_canRegisterFace && _faceRegisteredSemester != null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.accentGreen.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.accentGreen.withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.accentGreen.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.face_retouching_natural_rounded,
                  color: AppColors.accentGreen, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Face registered',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.accentGreen,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'For $_faceRegisteredSemester',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color:
                      colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.check_circle_rounded,
                color: AppColors.accentGreen, size: 20),
          ],
        ),
      );
    }

    final button = SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        key: _faceRegisterTargetKey,
        onPressed: _isOfflineMode ? null : _openRegisterFace,
        icon: const Icon(Icons.face_retouching_natural_rounded,
            size: 20),
        label: const Text(
          'Register Face for Attendance',
          style:
          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: BorderSide(
            color: _isOfflineMode
                ? Colors.grey
                : AppColors.primaryBlue,
            width: 1.8,
          ),
          foregroundColor: _isOfflineMode
              ? Colors.grey
              : AppColors.primaryBlue,
        ),
      ),
    );

    if (!needsOnboardingFace) return button;

    return AnimatedBuilder(
      animation: _headerFxController,
      builder: (_, __) {
        final t = _headerFxController.value;
        final spread = 1.5 + (t * 2.5);
        final blur = 12 + (t * 8);
        final buttonScale = 1 + (t * 0.03);
        final buttonLift = -2.0 - (t * 3.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Transform.translate(
              offset: Offset(0, buttonLift),
              child: Transform.scale(
                scale: buttonScale,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryBlue
                            .withOpacity(0.24),
                        blurRadius: blur,
                        spreadRadius: spread,
                      ),
                    ],
                  ),
                  child: button,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {},
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Text(
                'My Profile',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          actions: [
            const ThemeToggleButton(),
            const SizedBox(width: 8),
          ],
        ),
        body: AnimatedGradientBackground(
          child: SafeArea(
            child: BlocConsumer<StudentProfileCubit,
                StudentProfileState>(
              listener: (context, state) {
                if (state is StudentProfileLoaded) {
                  _saveProfileData(state.student);
                }
                if (state is StudentProfileError) {
                  setState(() => _isOfflineMode = true);
                }
              },
              builder: (context, state) {
                if (state is StudentProfileLoading &&
                    _cachedProfile == null) {
                  return ShimmerSkeleton(
                    child: Builder(
                      builder: (_) => const SkeletonProfile(),
                    ),
                  );
                }

                Map<String, dynamic>? studentData;
                if (state is StudentProfileLoaded) {
                  final student = state.student;
                  studentData = {
                    'id': student.id,
                    'fullName': student.fullName,
                    'email': student.email,
                    'phone': student.phone,
                    'major': student.major,
                    'gpa': student.gpa,
                    'academicLevel': student.academicLevel,
                  };
                } else if (_cachedProfile != null) {
                  studentData = _cachedProfile;
                }

                if (state is StudentProfileError &&
                    _cachedProfile == null) {
                  return _buildErrorState(
                      context,
                      ErrorMessages.toUserMessage(state.message),
                      theme,
                      colorScheme);
                }

                if (studentData == null) {
                  return ShimmerSkeleton(
                    child: Builder(
                      builder: (_) => const SkeletonProfile(),
                    ),
                  );
                }

                final fullName =
                (studentData['fullName'] ?? 'Unknown') as String;
                final studentId =
                (studentData['id'] ?? widget.studentId) as String;
                final email =
                (studentData['email'] ?? '') as String;
                final major =
                (studentData['major'] ?? '') as String;
                final gpa =
                (studentData['gpa'] ?? 0.0).toDouble();

                return RefreshIndicator(
                  onRefresh: _refreshData,
                  color: colorScheme.primary,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: SingleChildScrollView(
                      controller: _profileScrollController,
                      physics:
                      const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                          20, 8, 20, 32),
                      child: Column(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          _buildOfflineBanner(theme),

                          _buildHeroHeader(
                              theme, colorScheme, fullName, major),

                          const SizedBox(height: 64),

                          Center(
                            child: Text(
                              _isUploadingImage
                                  ? 'Uploading...'
                                  : _isOfflineMode
                                  ? 'Offline — cannot change photo'
                                  : 'Tap photo to change',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(
                                color: colorScheme.onSurface
                                    .withOpacity(0.45),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          Center(
                              child: _buildIdCard(
                                  theme, colorScheme, studentId)),
                          const SizedBox(height: 20),

                          _buildStatsRow(
                              theme, colorScheme, studentData),
                          const SizedBox(height: 28),

                          _sectionLabel('CONTACT INFORMATION',
                              theme, colorScheme),
                          _infoCardGroup(
                            colorScheme: colorScheme,
                            children: [
                              _infoRow(
                                context: context,
                                icon: Icons.email_outlined,
                                title: 'Email address',
                                value: email.isNotEmpty
                                    ? email
                                    : 'Not provided',
                                isMissing: email.isEmpty,
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          _sectionLabel('ACADEMIC DETAILS',
                              theme, colorScheme),
                          _infoCardGroup(
                            colorScheme: colorScheme,
                            children: [
                              _infoRow(
                                context: context,
                                icon: Icons.menu_book_rounded,
                                title: 'Major',
                                value: major.isNotEmpty
                                    ? major
                                    : 'Unknown',
                              ),
                              _infoRow(
                                context: context,
                                icon: Icons.grade_outlined,
                                title: 'GPA',
                                value: gpa.toStringAsFixed(2),
                                valueColor: _getGPAColor(gpa),
                              ),
                              _infoRow(
                                context: context,
                                icon: Icons.school_outlined,
                                title: 'Academic level',
                                value:
                                'Level ${studentData['academicLevel'] ?? 0}',
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          _sectionLabel('FACE RECOGNITION',
                              theme, colorScheme),
                          _buildFaceRegistrationSection(
                              theme, colorScheme),
                          const SizedBox(height: 24),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () =>
                                  LogoutButton.showLogoutDialog(
                                      context),
                              icon: const Icon(
                                  Icons.logout_rounded,
                                  color: Colors.white,
                                  size: 20),
                              label: const Text(
                                'Logout',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                const Color(0xFFF37721),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                    vertical: 15),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                  BorderRadius.circular(16),
                                ),
                                elevation: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Color _getGPAColor(double gpa) {
    if (gpa >= 3.5) return AppColors.accentGreen;
    if (gpa >= 2.5) return AppColors.primaryBlue;
    return AppColors.accentRed;
  }

  Widget _buildErrorState(BuildContext context, String message,
      ThemeData theme, ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_rounded,
                size: 56, color: colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'Unable to load profile',
              style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurface.withOpacity(0.6)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _refreshData,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 12)),
            ),
          ],
        ),
      ),
    );
  }
}