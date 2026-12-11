import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../services/profile_image_service.dart';
import '../../../services/secure_storage_service.dart';
import '../../../services/storage_keys.dart';

class _ProfileTemplate {
  final String name;
  final List<Color> gradient;
  final Color topBubbleColor;
  final Color bottomBubbleColor;

  const _ProfileTemplate({
    required this.name,
    required this.gradient,
    required this.topBubbleColor,
    required this.bottomBubbleColor,
  });
}

class ProfileCard extends StatefulWidget {
  final dynamic profile;
  final String? studentId;

  const ProfileCard({
    super.key,
    required this.profile,
    this.studentId,
  });

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard>
    with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _connectivity = Connectivity();
  String? _profileImageUrl;
  ImageProvider? _profileImageProvider;
  bool _isLoadingImage = true;
  bool _isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  late final AnimationController _statusPulse;
  late final AnimationController _bannerFx;
  int _templateIndex = 0;
  bool _templateLoaded = false;
  DateTime? _lastTemplateSyncAt;
  static final Map<String, ImageProvider> _profileImageCache = {};
  String? _lastResolvedStudentId;

  static const List<_ProfileTemplate> _templates = [
    _ProfileTemplate(
      name: 'Blue',
      gradient: [Color(0xFF3B82F6), Color(0xFF2563EB)],
      topBubbleColor: Color(0x14FFFFFF),
      bottomBubbleColor: Color(0x12FFFFFF),
    ),
    _ProfileTemplate(
      name: 'Green',
      gradient: [Color(0xFF10B981), Color(0xFF059669)],
      topBubbleColor: Color(0x1EFFFFFF),
      bottomBubbleColor: Color(0x16FFFFFF),
    ),
    _ProfileTemplate(
      name: 'Orange',
      gradient: [Color(0xFFF59E0B), Color(0xFFEA580C)],
      topBubbleColor: Color(0x16FFFFFF),
      bottomBubbleColor: Color(0x10FFFFFF),
    ),
    _ProfileTemplate(
      name: 'Purple',
      gradient: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
      topBubbleColor: Color(0x1CFFFFFF),
      bottomBubbleColor: Color(0x14FFFFFF),
    ),
    _ProfileTemplate(
      name: 'Teal',
      gradient: [Color(0xFF14B8A6), Color(0xFF0F766E)],
      topBubbleColor: Color(0x18FFFFFF),
      bottomBubbleColor: Color(0x12FFFFFF),
    ),
    _ProfileTemplate(
      name: 'Sunset',
      gradient: [Color(0xFFF97316), Color(0xFFEC4899)],
      topBubbleColor: Color(0x1AFFFFFF),
      bottomBubbleColor: Color(0x12FFFFFF),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _statusPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _bannerFx = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    )..repeat(reverse: true);
    _lastResolvedStudentId = _resolveStudentId();
    _loadProfileImage();
    _checkConnectivity();
    _loadTemplateChoice();
    _connectivitySubscription =
        _connectivity.onConnectivityChanged.listen(_updateConnectivity);
  }

  @override
  void didUpdateWidget(covariant ProfileCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentResolvedId = _resolveStudentId();
    if (currentResolvedId != _lastResolvedStudentId) {
      _lastResolvedStudentId = currentResolvedId;
      _isLoadingImage = true;
      _loadProfileImage();
    }
  }

  String _resolveStudentId() {
    if (widget.studentId != null && widget.studentId!.isNotEmpty) {
      return widget.studentId!;
    }
    try {
      final id = widget.profile.studentId?.toString();
      if (id != null && id.isNotEmpty) return id;
    } catch (_) {}
    try {
      final id = widget.profile.id?.toString();
      if (id != null && id.isNotEmpty) return id;
    } catch (_) {}
    return 'default_student';
  }

  String get _templateStorageKey =>
      StorageKeys.studentDashboardTemplate(_resolveStudentId());

  Future<void> _loadTemplateChoice() async {
    try {
      final saved = await SecureStorageService.getInt(_templateStorageKey);
      final index = (saved ?? 0).clamp(0, _templates.length - 1);
      if (mounted) {
        setState(() {
          _templateIndex = index;
          _templateLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _templateLoaded = true);
      }
    }
  }

  Future<void> _syncTemplateChoiceIfChanged() async {
    final now = DateTime.now();
    if (_lastTemplateSyncAt != null &&
        now.difference(_lastTemplateSyncAt!) < const Duration(milliseconds: 700)) {
      return;
    }
    _lastTemplateSyncAt = now;
    try {
      final saved = await SecureStorageService.getInt(_templateStorageKey);
      final index = (saved ?? 0).clamp(0, _templates.length - 1);
      if (!mounted) return;
      if (index != _templateIndex) {
        setState(() => _templateIndex = index);
      }
    } catch (_) {}
  }

  Future<void> _saveTemplateChoice(int index) async {
    await SecureStorageService.setInt(_templateStorageKey, index);
  }

  Future<void> _openTemplatePicker(BuildContext context) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
        final bg = isDark ? AppColors.bgCard : Colors.white;
        return Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _templates.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final t = _templates[i];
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
                                : (isDark ? Colors.white12 : Colors.black12),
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
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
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

  Future<void> _checkConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _updateConnectivity(results);
    } catch (_) {}
  }

  void _updateConnectivity(List<ConnectivityResult> results) {
    final online = results.any((r) =>
        r == ConnectivityResult.wifi ||
        r == ConnectivityResult.mobile ||
        r == ConnectivityResult.ethernet);
    if (mounted && _isOnline != online) {
      setState(() => _isOnline = online);
    }
    if (online) {
      if (_statusPulse.isAnimating) _statusPulse.stop();
      _statusPulse.value = 0.0;
    } else {
      if (!_statusPulse.isAnimating) _statusPulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _statusPulse.dispose();
    _bannerFx.dispose();
    super.dispose();
  }

  Future<void> _loadProfileImage() async {
    try {
      final studentId = _resolveStudentId();
      if (studentId.isEmpty || studentId == 'default_student') {
        setState(() => _isLoadingImage = false);
        return;
      }
      final cachedUrl = await _readAnyCachedProfileImage(studentId);
      if (cachedUrl != null && cachedUrl.isNotEmpty && mounted) {
        setState(() {
          _profileImageUrl = cachedUrl;
          _profileImageProvider = _getCachedProvider(cachedUrl);
          _isLoadingImage = false;
        });
      }
      final response = await _supabase
          .from('student')
          .select('profileimageurl')
          .eq('studentid', studentId)
          .maybeSingle();
      String? imageUrl = response?['profileimageurl'] as String?;
      imageUrl = _normalizeProfileImageUrl(imageUrl);

      // Extra fallback: if studentid lookup misses, try by numeric id.
      if ((imageUrl == null || imageUrl.isEmpty)) {
        try {
          final rawId = widget.profile.id?.toString();
          if (rawId != null && rawId.isNotEmpty) {
            final byId = await _supabase
                .from('student')
                .select('profileimageurl')
                .eq('id', rawId)
                .maybeSingle();
            imageUrl = _normalizeProfileImageUrl(
              byId?['profileimageurl'] as String?,
            );
          }
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          // Do not clear an already displayed cached image if remote is null.
          if (imageUrl != null && imageUrl.isNotEmpty) {
            _profileImageUrl = imageUrl;
            _profileImageProvider = _getCachedProvider(imageUrl);
          }
          _isLoadingImage = false;
        });
      }
      if (imageUrl != null && imageUrl.isNotEmpty) {
        await _cacheProfileImageForKnownIds(studentId, imageUrl);
        unawaited(_warmProfileImage(imageUrl));
      }
    } catch (e) {
      debugPrint('Error loading profile image: $e');
      await _loadFallbackLocalProfileImage();
      if (mounted) setState(() => _isLoadingImage = false);
    }
  }

  String? _normalizeProfileImageUrl(String? rawValue) {
    if (rawValue == null) return null;
    final value = rawValue.trim();
    if (value.isEmpty) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    // Support rows that store only storage path instead of public URL.
    return _supabase.storage.from('app-media').getPublicUrl(value);
  }

  Future<void> _loadFallbackLocalProfileImage() async {
    try {
      final studentId = _resolveStudentId();
      if (studentId.isEmpty || studentId == 'default_student') return;
      final localPath = await ProfileImageService.getProfileImagePath(studentId);
      if (localPath != null && localPath.isNotEmpty) {
        final file = File(localPath);
        if (await file.exists() && mounted) {
          setState(() {
            _profileImageUrl = localPath;
            _profileImageProvider = FileImage(file);
          });
          return;
        }
      }
      final cachedUrl = await _readAnyCachedProfileImage(studentId);
      if (cachedUrl != null && cachedUrl.isNotEmpty && mounted) {
        setState(() {
          _profileImageUrl = cachedUrl;
          _profileImageProvider = _getCachedProvider(cachedUrl);
        });
      }
    } catch (_) {}
  }

  Future<String?> _readAnyCachedProfileImage(String studentId) async {
    final byStudentId =
        await SecureStorageService.getString('cached_profile_image_$studentId');
    if (byStudentId != null && byStudentId.isNotEmpty) return byStudentId;

    final storedStudentId =
        await SecureStorageService.getString(StorageKeys.studentId);
    if (storedStudentId != null && storedStudentId.isNotEmpty) {
      final byStoredStudentId = await SecureStorageService.getString(
        'cached_profile_image_$storedStudentId',
      );
      if (byStoredStudentId != null && byStoredStudentId.isNotEmpty) {
        return byStoredStudentId;
      }
    }

    final userId = await SecureStorageService.getString(StorageKeys.userId);
    if (userId != null && userId.isNotEmpty) {
      final byUserId =
          await SecureStorageService.getString('cached_profile_image_$userId');
      if (byUserId != null && byUserId.isNotEmpty) return byUserId;
    }

    return null;
  }

  Future<void> _cacheProfileImageForKnownIds(
    String studentId,
    String imageUrl,
  ) async {
    await SecureStorageService.setString(
      'cached_profile_image_$studentId',
      imageUrl,
    );
    final userId = await SecureStorageService.getString(StorageKeys.userId);
    if (userId != null && userId.isNotEmpty) {
      await SecureStorageService.setString(
        'cached_profile_image_$userId',
        imageUrl,
      );
    }
  }

  ImageProvider _getCachedProvider(String imageUrl) {
    return _profileImageCache.putIfAbsent(imageUrl, () => NetworkImage(imageUrl));
  }

  Future<void> _warmProfileImage(String imageUrl) async {
    if (!mounted) return;
    try {
      await precacheImage(_getCachedProvider(imageUrl), context);
    } catch (_) {}
  }

  String _getInitials(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  String _heroTag() {
    if (widget.studentId != null && widget.studentId!.isNotEmpty) {
      return 'profile_image_dashboard_${widget.studentId}';
    }
    try {
      return 'profile_image_dashboard_${widget.profile.studentId}';
    } catch (_) {
      try {
        return 'profile_image_dashboard_${widget.profile.id}';
      } catch (_) {
        return 'profile_image_dashboard';
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncTemplateChoiceIfChanged();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final String fullName = widget.profile.fullName ?? 'Unknown';
    final String major = widget.profile.major ?? 'Unknown';
    final dynamic level = widget.profile.academicLevel ?? 0;
    final dynamic semester = widget.profile.semester ?? '—';
    final double gpa = widget.profile.gpa ?? 0.0;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, 12 * (1 - value)),
        child: Opacity(
          opacity: value,
          child: _buildCard(
              context, isDark, fullName, major, level, semester, gpa),
        ),
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    bool isDark,
    String fullName,
    String major,
    dynamic level,
    dynamic semester,
    double gpa,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Blue hero banner
        _buildHeroBanner(isDark),

        // ── Floating white card overlaps the banner
        Transform.translate(
          offset: const Offset(0, -1),
          child: _buildFloatingCard(
              context, isDark, fullName, major, level, semester, gpa),
        ),
      ],
    );
  }

  Widget _buildHeroBanner(bool isDark) {
    final template = _templates[_templateIndex];
    return AnimatedBuilder(
      animation: _bannerFx,
      builder: (_, __) {
        final shouldReduceMotion =
            MediaQuery.maybeOf(context)?.disableAnimations ??
                WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
                    .disableAnimations;
        final t = shouldReduceMotion ? 0.5 : _bannerFx.value;
        final topShift = (t - 0.5) * 10;
        final bottomShift = (0.5 - t) * 8;
        final microA = (t - 0.5) * 7;
        final microB = (0.5 - t) * 6;
        final microC = (t - 0.5) * 5;
        final blendA = template.gradient.first.withOpacity(0.42 + (t * 0.12));
        final blendB = template.gradient.last.withOpacity(0.34 + (t * 0.10));
        final highlightA =
            Color.alphaBlend(Colors.white.withOpacity(0.34), blendA);
        final highlightB =
            Color.alphaBlend(Colors.white.withOpacity(0.28), blendB);

        return Container(
          height: 72,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      template.gradient.last.withOpacity(0.82),
                      template.gradient.first.withOpacity(0.82),
                    ]
                  : template.gradient,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -34 + topShift,
                right: -26,
                child: Container(
                  width: 128,
                  height: 128,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [highlightA, blendA.withOpacity(0.0)],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -24 + bottomShift,
                left: -18,
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [highlightB, blendB.withOpacity(0.0)],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 10 + (topShift * 0.35),
                left: 24,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.15),
                  ),
                ),
              ),
              Positioned(
                top: 18 + (topShift * 0.28) + (microA * 0.25),
                left: 74 + (microB * 0.22),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.14),
                  ),
                ),
              ),
              Positioned(
                bottom: 8 + (bottomShift * 0.25) - (microC * 0.22),
                left: 36 - (microA * 0.24),
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.15),
                  ),
                ),
              ),
              Positioned(
                top: 12 + (topShift * 0.2) + (microB * 0.24),
                right: 74 + (microC * 0.20),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.13),
                  ),
                ),
              ),
              Positioned(
                bottom: 14 + (bottomShift * 0.3) + (microA * 0.20),
                right: 130 - (microB * 0.20),
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.16),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _templateLoaded
                        ? () => _openTemplatePicker(context)
                        : null,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withOpacity(0.28)),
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
            ],
          ),
        );
      },
    );
  }

  Widget _buildFloatingCard(
    BuildContext context,
    bool isDark,
    String fullName,
    String major,
    dynamic level,
    dynamic semester,
    double gpa,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlueStrong
              : AppColors.primaryBlue.withOpacity(0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.45)
                : AppColors.primaryBlue.withOpacity(0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.06),
              blurRadius: 20,
            ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Avatar row: avatar overlaps banner via negative offset
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Transform.translate(
                offset: const Offset(0, -28),
                child: Hero(
                  tag: _heroTag(),
                  child: _buildAvatar(isDark, fullName),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        fullName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.tertiaryBlack,
                          height: 1.25,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      // Inline tags — all from real API data
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _buildTag(
                            label: major,
                            bgColor: isDark
                                ? AppColors.bgSurface
                                : const Color(0xFFE6F1FB),
                            textColor: isDark
                                ? AppColors.textCodeDark
                                : const Color(0xFF0C447C),
                          ),
                          _buildTag(
                            label: 'Level $level',
                            bgColor: isDark
                                ? const Color(0xFF0F3B25)
                                : const Color(0xFFDCFCE7),
                            textColor: isDark
                                ? const Color(0xFF86EFAC)
                                : const Color(0xFF15803D),
                          ),
                          _buildTag(
                            label: _semesterChipLabel(semester),
                            bgColor: isDark
                                ? const Color(0xFF4A2A05)
                                : const Color(0xFFFFEDD5),
                            textColor: isDark
                                ? const Color(0xFFF9B16A)
                                : AppColors.offlineOrange,
                            maxWidth: 170,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ── Divider
          Divider(
            height: 1,
            thickness: 1,
            color: isDark
                ? AppColors.borderDark.withOpacity(0.5)
                : AppColors.primaryBlue.withOpacity(0.10),
          ),
          const SizedBox(height: 16),

          // ── GPA section: number + ring
          _buildGpaSection(isDark, gpa),
          const SizedBox(height: 16),

          // ── Orange GPA bar
          _buildGpaBar(isDark, gpa),
        ],
      ),
    );
  }

  Widget _buildAvatar(bool isDark, String fullName) {
    return AnimatedBuilder(
      animation: _statusPulse,
      builder: (context, child) {
        final pulseT = _isOnline ? 0.0 : _statusPulse.value;
        const onlineColor = Color(0xFF22C55E);
        const offlineColor = Color(0xFFEAB308);
        final ringColor = _isOnline ? onlineColor : offlineColor;
        final glowOpacity = _isOnline
            ? (isDark ? 0.30 : 0.22)
            : (isDark ? (0.22 + 0.18 * pulseT) : (0.18 + 0.16 * pulseT));

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ringColor,
                border: Border.all(
                  color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: ringColor.withOpacity(glowOpacity),
                    blurRadius: _isOnline ? 14 : (12 + 10 * pulseT),
                    spreadRadius: _isOnline ? 0.2 : (0.2 + 1.2 * pulseT),
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: _isLoadingImage
                  ? CircleAvatar(
                      radius: 36,
                      backgroundColor: isDark
                          ? AppColors.bgSurface
                          : const Color(0xFFE6F1FB),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryBlue,
                      ),
                    )
                  : CircleAvatar(
                      radius: 36,
                      backgroundColor: isDark
                          ? AppColors.bgSurface
                          : const Color(0xFF185FA5),
                      backgroundImage: _profileImageProvider,
                      onBackgroundImageError: _profileImageProvider == null
                          ? null
                          : (_, __) {
                              if (!mounted) return;
                              // Avoid triggering setState synchronously while the
                              // image pipeline is painting.
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                setState(() {
                                  _profileImageUrl = null;
                                  _profileImageProvider = null;
                                });
                              });
                            },
                      child:
                          _profileImageUrl == null || _profileImageUrl!.isEmpty
                              ? Text(
                                  _getInitials(fullName),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.5,
                                  ),
                                )
                              : null,
                    ),
            ),
            // Online / offline dot
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ringColor,
                  border: Border.all(
                    color: isDark ? AppColors.bgCard : Colors.white,
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTag({
    required String label,
    required Color bgColor,
    required Color textColor,
    double maxWidth = 120,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }

  String _semesterChipLabel(dynamic semester) {
    final raw = semester?.toString().trim() ?? '';
    if (raw.isEmpty) return 'Sem -';
    return 'Sem $raw';
  }

  Widget _buildGpaSection(bool isDark, double gpa) {
    final gpaFraction = (gpa / 4.0).clamp(0.0, 1.0);

    String statusLabel;
    Color statusColor;
    if (gpa >= 3.5) {
      statusLabel = 'Excellent';
      statusColor = const Color(0xFF1D9E75);
    } else if (gpa >= 3.0) {
      statusLabel = 'Very Good';
      statusColor = const Color(0xFF1D9E75);
    } else if (gpa >= 2.0) {
      statusLabel = 'Good';
      statusColor = const Color(0xFF1D9E75);
    } else {
      statusLabel = 'Needs improvement';
      statusColor = const Color(0xFFD85A30);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Left: label + number + status
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cumulative GPA',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? AppColors.textMutedDark
                      : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    gpa.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.tertiaryBlack,
                      height: 1,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '/ 4.00',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColors.textMutedDark
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.arrow_upward_rounded,
                    size: 12,
                    color: statusColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Right: circular progress ring
        SizedBox(
          width: 72,
          height: 72,
          child: CustomPaint(
            painter: _GpaRingPainter(
              progress: gpaFraction,
              isDark: isDark,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'GPA',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textMutedDark
                          : AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '${(gpaFraction * 100).round()}%',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.tertiaryBlack,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGpaBar(bool isDark, double gpa) {
    final gpaFraction = (gpa / 4.0).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFF37721), Color(0xFFE06510)],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF37721).withOpacity(0.38),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.star_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'GPA: ${gpa.toStringAsFixed(2)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
                letterSpacing: 0.1,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(20),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${(gpaFraction * 100).round()}% of 4.0',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom painter for the GPA circular ring.
class _GpaRingPainter extends CustomPainter {
  final double progress;
  final bool isDark;

  _GpaRingPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 6;
    const strokeWidth = 6.0;

    final trackPaint = Paint()
      ..color = isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE5E7EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final progressPaint = Paint()
        ..color = const Color(0xFFF37721)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -3.14159 / 2,
        2 * 3.14159 * progress,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_GpaRingPainter old) =>
      old.progress != progress || old.isDark != isDark;
}
